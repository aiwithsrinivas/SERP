import type { InputHTMLAttributes } from 'react';

/** Labelled input with an inline, programmatically linked error (WCAG 1.3.1, 3.3.1). */
export function Field({ id, label, error, hint, ...input }: InputHTMLAttributes<HTMLInputElement> & {
  id: string; label: string; error?: string | null; hint?: string;
}) {
  const describedBy = [hint ? `${id}-hint` : null, error ? `${id}-error` : null].filter(Boolean).join(' ') || undefined;
  return (
    <div className="grid gap-1.5">
      <label htmlFor={id} className="text-sm font-medium text-fg">{label}</label>
      {hint ? <p id={`${id}-hint`} className="text-xs text-muted">{hint}</p> : null}
      <input id={id} className="input" aria-invalid={error ? true : undefined} aria-describedby={describedBy} {...input} />
      {error ? <p id={`${id}-error`} className="field-error">{error}</p> : null}
    </div>
  );
}
