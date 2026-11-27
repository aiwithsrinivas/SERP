'use client';

import { useEffect, useMemo, useRef, useState } from 'react';
import { useTranslations } from 'next-intl';
import { answerText, cleanAnswers, formText, visibleKeys, type AnswerErrors, type Answers, type FormDefinition, type FormField } from '@serp/db/forms';
import { numberFromInput, sectionErrors, visibleSections } from '@/lib/form-steps';

/**
 * Renders a form version's definition (config.form_versions.definition, DATABASE_DESIGN §7.4) as accessible inputs, keeps
 * the answers in state and posts them as JSON in one hidden input, so it works inside any server-action <form>. Reusable
 * by the field app (PWA slice): it needs only the `forms` message namespace (add it to the PWA section's
 * SECTION_NAMESPACES) and no server code.
 *
 * Props:
 *  - definition   the published version's definition (validated with formDefinitionSchema before it reaches here)
 *  - locale       'te' | 'en': labels, options and units in that language (Telugu falls back to English)
 *  - initialAnswers  a draft's or a returned report's answers (cleaned against the definition on mount)
 *  - errors       { field key: AnswerError code or 'forms.errors.<code>' } from the server / database (shown under each field)
 *  - name         hidden input name carrying JSON.stringify(answers) (default 'answers'); hidden fields' answers are dropped
 *  - layout       'all' (every section on one page, the portal default) | 'steps' (one section per step with Step n / N,
 *                 a progress bar, Next checking only the current step, and a last "Check and send" step with Change:
 *                 MOBILE_ARCHITECTURE §6)
 *  - onChange     called with the cleaned answers on every change (the PWA saves its outbox draft here)
 *  - onStepsDone  steps layout only: called when the user reaches the check step with valid answers (the PWA can enable Send)
 *  - disabled     read-only rendering of the inputs
 *  - idPrefix     prefix of input ids when two renderers share a page (default 'q')
 * Every rule (required, show_if, limits, options) comes from the definition; the database checks the answers again.
 */
export interface FormRendererProps {
  definition: FormDefinition;
  locale: string;
  initialAnswers?: Record<string, unknown>;
  errors?: Record<string, string>;
  name?: string;
  layout?: 'all' | 'steps';
  onChange?: (answers: Answers) => void;
  onStepsDone?: (answers: Answers) => void;
  disabled?: boolean;
  idPrefix?: string;
}

type Raw = Record<string, unknown>;

export { numberFromInput, sectionErrors, visibleSections } from '@/lib/form-steps';

export function FormRenderer({
  definition, locale, initialAnswers, errors, name = 'answers', layout = 'all', onChange, onStepsDone, disabled, idPrefix = 'q',
}: FormRendererProps) {
  const t = useTranslations('forms');
  const [answers, setAnswers] = useState<Raw>(() => cleanAnswers(definition, initialAnswers ?? {}));
  const [stepErrors, setStepErrors] = useState<AnswerErrors>({});
  const [step, setStep] = useState(0);
  const heading = useRef<HTMLHeadingElement>(null);
  const cleaned = useMemo(() => cleanAnswers(definition, answers), [definition, answers]);
  const shown = useMemo(() => visibleKeys(definition, answers), [definition, answers]);
  const sections = useMemo(() => visibleSections(definition, answers), [definition, answers]);
  const words = { yes: t('yes'), no: t('no') };
  const tx = (en: string, te: string | null | undefined) => formText(locale, en, te);

  useEffect(() => { onChange?.(cleaned); }, [cleaned, onChange]);

  const set = (key: string, value: unknown) => {
    setAnswers((a) => {
      const next = { ...a };
      if (value === undefined || value === '' || (Array.isArray(value) && value.length === 0)) delete next[key];
      else next[key] = value;
      return next;
    });
    setStepErrors((e) => Object.fromEntries(Object.entries(e).filter(([k]) => k !== key)) as AnswerErrors);
  };

  const errorFor = (key: string): string | null => {
    const raw = stepErrors[key] ?? errors?.[key];
    if (!raw) return null;
    const code = raw.startsWith('forms.errors.') ? raw.slice('forms.errors.'.length) : raw;
    return t.has(`errors.${code}`) ? t(`errors.${code}`) : t('errors.type');
  };

  const fieldView = (f: FormField) => {
    if (!shown.has(f.key)) return null;
    const id = `${idPrefix}-${f.key}`;
    const error = errorFor(f.key);
    const help = f.help_en ? tx(f.help_en, f.help_te) : null;
    const describedBy = [help ? `${id}-help` : null, error ? `${id}-error` : null].filter(Boolean).join(' ') || undefined;
    const label = (
      <span className="flex flex-wrap items-baseline gap-1">
        <span>{tx(f.label_en, f.label_te)}</span>
        {f.required ? <span aria-hidden="true" className="text-muted">*</span> : <span className="text-xs text-muted">{t('optional')}</span>}
      </span>
    );
    const helpEl = help ? <p id={`${id}-help`} className="text-xs text-muted">{help}</p> : null;
    const errorEl = error ? <p id={`${id}-error`} className="field-error">{error}</p> : null;
    const v = answers[f.key];
    const unit = 'unit_en' in f && f.unit_en ? tx(f.unit_en, f.unit_te) : null;

    if (f.type === 'yes_no' || f.type === 'select' || f.type === 'multi_select') {
      const options = f.type === 'yes_no'
        ? [{ value: 'true', label: words.yes }, { value: 'false', label: words.no }]
        : f.options.map((o) => ({ value: o.value, label: tx(o.label_en, o.label_te) }));
      const multi = f.type === 'multi_select';
      const chosen = (value: string) => multi ? Array.isArray(v) && (v as string[]).includes(value)
        : f.type === 'yes_no' ? String(v) === value : v === value;
      return (
        <fieldset key={f.key} className="fld-question" data-testid={`q-${f.key}`} aria-describedby={describedBy}
          aria-invalid={error ? true : undefined} aria-required={f.required ? true : undefined}>
          <legend className="text-sm font-medium">{label}</legend>
          {helpEl}
          <div className="fld-choices">
            {options.map((o) => (
              <label key={o.value} className="fld-choice" data-checked={chosen(o.value) ? 'true' : undefined}>
                <input type={multi ? 'checkbox' : 'radio'} name={`${id}-choice`} value={o.value} checked={chosen(o.value)} disabled={disabled}
                  onChange={(e) => {
                    if (multi) {
                      const list = Array.isArray(v) ? [...(v as string[])] : [];
                      set(f.key, e.target.checked ? [...list, o.value] : list.filter((x) => x !== o.value));
                    } else {
                      set(f.key, f.type === 'yes_no' ? o.value === 'true' : o.value);
                    }
                  }} />
                <span>{o.label}</span>
              </label>
            ))}
          </div>
          {errorEl}
        </fieldset>
      );
    }

    const common = {
      id, disabled, 'aria-invalid': error ? true : undefined, 'aria-describedby': describedBy, 'aria-required': f.required ? true : undefined,
    } as const;
    let input;
    if (f.type === 'text') {
      const max = f.max_length ?? 300;
      input = max > 120
        ? <textarea {...common} className="input fld-textarea" maxLength={max} rows={3} value={typeof v === 'string' ? v : ''}
            onChange={(e) => set(f.key, e.target.value)} />
        : <input {...common} className="input" maxLength={max} value={typeof v === 'string' ? v : ''} onChange={(e) => set(f.key, e.target.value)} />;
    } else if (f.type === 'date') {
      input = <input {...common} type="date" className="input" value={typeof v === 'string' ? v : ''} onChange={(e) => set(f.key, e.target.value || undefined)} />;
    } else if (f.type === 'count') {
      const n = typeof v === 'number' ? v : null;
      const step = (d: number) => set(f.key, Math.max(f.min ?? 0, Math.min(f.max ?? Number.MAX_SAFE_INTEGER, (n ?? 0) + d)));
      input = (
        <div className="fld-stepper">
          <button type="button" className="btn btn-ghost" onClick={() => step(-1)} disabled={disabled}
            aria-label={t('less', { label: tx(f.label_en, f.label_te) })}>−</button>
          <input {...common} className="input tabular" inputMode="numeric" value={v === undefined ? '' : String(v)}
            onChange={(e) => set(f.key, numberFromInput(e.target.value))} />
          <button type="button" className="btn btn-ghost" onClick={() => step(1)} disabled={disabled}
            aria-label={t('more', { label: tx(f.label_en, f.label_te) })}>+</button>
        </div>
      );
    } else {
      input = <input {...common} className="input tabular" inputMode="decimal" value={v === undefined ? '' : String(v)}
        onChange={(e) => set(f.key, numberFromInput(e.target.value))} />;
    }
    return (
      <div key={f.key} className="fld-question" data-testid={`q-${f.key}`}>
        <label htmlFor={id} className="text-sm font-medium">{label}</label>
        {helpEl}
        <div className="flex items-center gap-2">
          {unit === '₹' ? <span aria-hidden="true">₹</span> : null}
          {input}
          {unit && unit !== '₹' ? <span className="text-sm text-muted">{unit}</span> : null}
        </div>
        {errorEl}
      </div>
    );
  };

  const hidden = <input type="hidden" name={name} value={JSON.stringify(cleaned)} />;
  const note = definition.note_en ? <p className="text-sm text-muted">{tx(definition.note_en, definition.note_te)}</p> : null;

  if (layout === 'all') {
    return (
      <div className="grid gap-5" data-testid="form-renderer">
        {hidden}
        {note}
        {definition.sections.map((s) => (s.fields.some((f) => shown.has(f.key)) ? (
          <fieldset key={s.key} className="fld-section" data-testid={`section-${s.key}`}>
            <legend className="text-base font-semibold">{tx(s.title_en, s.title_te)}</legend>
            {s.description_en ? <p className="text-sm text-muted">{tx(s.description_en, s.description_te)}</p> : null}
            <div className="grid gap-4">{s.fields.map(fieldView)}</div>
          </fieldset>
        ) : null))}
      </div>
    );
  }

  // Steps: one section per step, then "Check and send".
  const total = sections.length + 1;
  const current = Math.min(step, total - 1);
  const onCheck = current === total - 1;
  const go = (n: number) => {
    setStep(n);
    requestAnimationFrame(() => heading.current?.focus());
  };
  const next = () => {
    const errs = sectionErrors(definition, answers, sections[current]!);
    if (Object.keys(errs).length > 0) { setStepErrors(errs); return; }
    if (current + 1 === total - 1) onStepsDone?.(cleaned);
    go(current + 1);
  };
  const section = onCheck ? null : definition.sections[sections[current]!]!;
  return (
    <div className="grid gap-4" data-testid="form-renderer" data-layout="steps">
      {hidden}
      <div className="grid gap-1.5">
        <p className="text-sm text-muted" aria-live="polite">{t('step', { n: current + 1, total })}</p>
        <div className="fld-progress" role="progressbar" aria-valuemin={1} aria-valuemax={total} aria-valuenow={current + 1}
          aria-label={t('progress')}>
          <span style={{ width: `${Math.round(((current + 1) / total) * 100)}%` }} />
        </div>
      </div>
      <h2 ref={heading} tabIndex={-1} className="text-lg font-semibold">{section ? tx(section.title_en, section.title_te) : t('check')}</h2>
      {section ? <div className="grid gap-4">{section.fields.map(fieldView)}</div> : (
        <dl className="fld-answers">
          {sections.map((si, n) => definition.sections[si]!.fields.filter((f) => shown.has(f.key)).map((f) => (
            <div key={f.key} className="fld-answer">
              <dt>{tx(f.label_en, f.label_te)}</dt>
              <dd>{answerText(f, cleaned[f.key], locale, words)}</dd>
              <dd><button type="button" className="btn btn-ghost btn-sm" onClick={() => go(n)}
                aria-label={t('changeOf', { label: tx(f.label_en, f.label_te) })}>{t('change')}</button></dd>
            </div>
          )))}
        </dl>
      )}
      <div className="flex flex-wrap gap-3">
        {current > 0 ? <button type="button" className="btn btn-ghost" onClick={() => go(current - 1)}>{t('back')}</button> : null}
        {!onCheck ? <button type="button" className="btn btn-primary" onClick={next}>{t('next')}</button> : null}
      </div>
    </div>
  );
}

/** Read-only answers of a submission (record page, review panel): every visible question with its answer. */
export function AnswersView({ definition, answers, locale, yes, no, testId = 'answers' }: {
  definition: FormDefinition; answers: Record<string, unknown>; locale: string; yes: string; no: string; testId?: string;
}) {
  const clean = cleanAnswers(definition, answers);
  const shown = visibleKeys(definition, clean);
  return (
    <div className="grid gap-4" data-testid={testId}>
      {definition.sections.map((s) => {
        const fields = s.fields.filter((f) => shown.has(f.key));
        if (fields.length === 0) return null;
        return (
          <section key={s.key} className="grid gap-2" aria-label={formText(locale, s.title_en, s.title_te)}>
            <h3 className="text-sm font-semibold">{formText(locale, s.title_en, s.title_te)}</h3>
            <dl className="fld-answers">
              {fields.map((f) => (
                <div key={f.key} className="fld-answer">
                  <dt>{formText(locale, f.label_en, f.label_te)}</dt>
                  <dd data-testid={`a-${f.key}`}>{answerText(f, clean[f.key], locale, { yes, no })}</dd>
                </div>
              ))}
            </dl>
          </section>
        );
      })}
    </div>
  );
}
