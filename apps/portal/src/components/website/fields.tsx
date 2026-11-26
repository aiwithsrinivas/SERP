import type { ReactNode } from 'react';

/**
 * Labelled inputs for the Website Manager forms with inline, programmatically linked errors (WCAG 1.3.1, 3.3.1).
 * `langLabel` adds the content language to the accessible name ("Office name (Telugu)"); `lang` marks Telugu input.
 */
interface Common {
  name: string;
  label: string;
  langLabel?: string;
  lang?: 'te' | 'en';
  hint?: string;
  error?: string | null;
  required?: boolean;
}

function Label({ id, label, langLabel, required }: { id: string; label: string; langLabel?: string; required?: boolean }) {
  return (
    <span className="flex gap-1 text-sm font-medium text-fg">
      <label htmlFor={id}>
        {label}
        {langLabel ? <span className="sr-only"> ({langLabel})</span> : null}
      </label>
      {required ? <span aria-hidden="true" className="text-muted">*</span> : null}
    </span>
  );
}

const describe = (id: string, hint?: string, error?: string | null) =>
  [hint ? `${id}-hint` : null, error ? `${id}-error` : null].filter(Boolean).join(' ') || undefined;

function Shell({ id, hint, error, children, label }: { id: string; hint?: string; error?: string | null; children: ReactNode; label: ReactNode }) {
  return (
    <div className="grid gap-1.5">
      {label}
      {hint ? <p id={`${id}-hint`} className="text-xs text-muted">{hint}</p> : null}
      {children}
      {error ? <p id={`${id}-error`} className="field-error">{error}</p> : null}
    </div>
  );
}

export function TextInput({ name, label, langLabel, lang, hint, error, required, defaultValue, type = 'text', maxLength, inputMode, autoComplete = 'off', min, max }: Common & {
  defaultValue?: string | null; type?: string; maxLength?: number; inputMode?: 'numeric' | 'decimal' | 'tel' | 'email' | 'text';
  autoComplete?: string; min?: string; max?: string;
}) {
  const id = `f-${name}`;
  return (
    <Shell id={id} hint={hint} error={error} label={<Label id={id} label={label} langLabel={langLabel} required={required} />}>
      <input id={id} name={name} type={type} lang={lang} className="input" defaultValue={defaultValue ?? ''} maxLength={maxLength}
        inputMode={inputMode} autoComplete={autoComplete} min={min} max={max} required={required}
        aria-invalid={error ? true : undefined} aria-describedby={describe(id, hint, error)} />
    </Shell>
  );
}

export function TextArea({ name, label, langLabel, lang, hint, error, required, defaultValue, maxLength, rows = 6 }: Common & {
  defaultValue?: string | null; maxLength?: number; rows?: number;
}) {
  const id = `f-${name}`;
  return (
    <Shell id={id} hint={hint} error={error} label={<Label id={id} label={label} langLabel={langLabel} required={required} />}>
      <textarea id={id} name={name} lang={lang} className="input" defaultValue={defaultValue ?? ''} maxLength={maxLength} rows={rows}
        required={required} aria-invalid={error ? true : undefined} aria-describedby={describe(id, hint, error)} />
    </Shell>
  );
}

export function SelectInput({ name, label, hint, error, required, defaultValue, options, emptyLabel }: Common & {
  defaultValue?: string | null; options: { value: string; label: string }[]; emptyLabel?: string;
}) {
  const id = `f-${name}`;
  return (
    <Shell id={id} hint={hint} error={error} label={<Label id={id} label={label} required={required} />}>
      <select id={id} name={name} className="input" defaultValue={defaultValue ?? ''} required={required}
        aria-invalid={error ? true : undefined} aria-describedby={describe(id, hint, error)}>
        {emptyLabel !== undefined ? <option value="">{emptyLabel}</option> : null}
        {options.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
      </select>
    </Shell>
  );
}

/** English and Telugu side by side (one column on phones). */
export function Bilingual({ en, te, enTitle, teTitle }: { en: ReactNode; te: ReactNode; enTitle: string; teTitle: string }) {
  return (
    <div className="bi-grid">
      <section className="bi-col" aria-label={enTitle}><h3>{enTitle}</h3>{en}</section>
      <section className="bi-col" aria-label={teTitle}><h3>{teTitle}</h3>{te}</section>
    </div>
  );
}
