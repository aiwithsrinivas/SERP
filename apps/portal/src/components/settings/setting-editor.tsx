'use client';

import { useActionState } from 'react';
import { useTranslations } from 'next-intl';
import type { SettingDefinition, SettingScope } from '@serp/db/settings';
import { Notice } from '@/components/notice';
import { submitWithoutReset } from '@/components/website/use-submit';
import { resetSettingAction, saveSettingAction, type SettingsFormState } from '@/app/actions/settings';

export interface EditorOption { value: string; label: string }

/**
 * The typed editor of one setting (DATABASE_DESIGN §7.1): one input drawn from the definition's type, allowed values and
 * range (boolean → two radio buttons, enum → a list, integer / number → a number field with its range, url / phone / text →
 * a text field). Shown only when the database says the user may write this value; the server checks again (Zod, then
 * core.setting_value_problem and RLS). "Reset to default" removes the district's own value.
 */
export function SettingEditor({ district, def, label, scope, text, rowVersion, resetVersion, options, hint }: {
  district: string;
  def: SettingDefinition;
  /** The setting's label, added to the input's accessible name. */
  label: string;
  scope: SettingScope;
  /** Current value as editor text ('' = not set). */
  text: string;
  /** row_version of the row being written (null = no row yet). */
  rowVersion: number | null;
  /** row_version of the district's own value when "Reset to default" applies (district scope, overridden); else null. */
  resetVersion: number | null;
  /** Choices for boolean and enum settings (value + translated label). */
  options: EditorOption[];
  hint: string | null;
}) {
  const t = useTranslations('settings');
  const tr = useTranslations();
  const [saved, save, saving] = useActionState<SettingsFormState, FormData>(saveSettingAction, {});
  const [reset, doReset, resetting] = useActionState<SettingsFormState, FormData>(resetSettingAction, {});
  // Only the outcome of the latest of the two forms is shown.
  const latest = (reset.at ?? 0) > (saved.at ?? 0) ? reset : saved;
  const id = `set-${scope}-${def.key.replace(/[^a-z0-9]/g, '-')}`;
  const error = saved.fields?.value ? tr(saved.fields.value) : null;
  const describedBy = [hint ? `${id}-hint` : null, error ? `${id}-error` : null].filter(Boolean).join(' ') || undefined;
  const fieldLabel = (
    <>
      {t('editor.label')}
      <span className="sr-only">: {label}</span>
    </>
  );

  let input;
  if (def.value_type === 'boolean') {
    input = (
      <fieldset className="grid gap-1.5" aria-describedby={describedBy}>
        <legend className="text-sm font-medium text-fg">{fieldLabel}</legend>
        <div className="flex flex-wrap gap-4">
          {options.map((o) => (
            <label key={o.value} className="set-choice">
              <input type="radio" name="value" value={o.value} defaultChecked={text === o.value} />
              <span>{o.label}</span>
            </label>
          ))}
        </div>
      </fieldset>
    );
  } else if (def.value_type === 'enum' || (def.allowed_values && def.allowed_values.length > 0)) {
    input = (
      <div className="grid gap-1.5">
        <label htmlFor={id} className="text-sm font-medium text-fg">{fieldLabel}</label>
        <select id={id} name="value" className="input" defaultValue={text} aria-invalid={error ? true : undefined} aria-describedby={describedBy}>
          {def.nullable ? <option value="">{t('notSet')}</option> : null}
          {options.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
        </select>
      </div>
    );
  } else {
    const numeric = def.value_type === 'integer' || def.value_type === 'number';
    const type = numeric ? 'number' : def.value_type === 'url' ? 'url' : def.value_type === 'phone' ? 'tel' : 'text';
    input = (
      <div className="grid gap-1.5">
        <label htmlFor={id} className="text-sm font-medium text-fg">{fieldLabel}</label>
        <input id={id} name="value" type={type} className="input set-input" defaultValue={text} autoComplete="off"
          inputMode={numeric ? (def.value_type === 'integer' ? 'numeric' : 'decimal') : def.value_type === 'phone' ? 'tel' : undefined}
          min={numeric && def.min_value !== null ? String(def.min_value) : undefined}
          max={numeric && def.max_value !== null ? String(def.max_value) : undefined}
          step={def.value_type === 'integer' ? 1 : numeric ? 'any' : undefined}
          maxLength={!numeric && def.max_length !== null ? def.max_length : undefined}
          aria-invalid={error ? true : undefined} aria-describedby={describedBy} />
      </div>
    );
  }

  return (
    <div className="set-editor grid gap-3">
      <form onSubmit={submitWithoutReset(save)} className="grid gap-3" noValidate data-testid="setting-form">
        <input type="hidden" name="district" value={district} />
        <input type="hidden" name="key" value={def.key} />
        <input type="hidden" name="scope" value={scope} />
        <input type="hidden" name="rowVersion" value={rowVersion === null ? '' : String(rowVersion)} />
        {input}
        {hint ? <p id={`${id}-hint`} className="text-xs text-muted">{hint}</p> : null}
        {error ? <p id={`${id}-error`} className="field-error">{error}</p> : null}
        <div className="flex flex-wrap gap-3">
          <button type="submit" className="btn btn-primary" disabled={saving} aria-busy={saving}>
            {scope === 'platform' ? t('editor.saveDefault') : t('editor.save')}
          </button>
        </div>
      </form>
      {resetVersion !== null ? (
        <form onSubmit={submitWithoutReset(doReset)} className="grid gap-1.5">
          <input type="hidden" name="district" value={district} />
          <input type="hidden" name="key" value={def.key} />
          <input type="hidden" name="rowVersion" value={String(resetVersion)} />
          <button type="submit" className="btn btn-ghost w-fit" disabled={resetting} aria-busy={resetting}>{t('editor.reset')}</button>
          <p className="text-xs text-muted">{t('editor.resetHint')}</p>
        </form>
      ) : null}
      {latest.error && !(latest === saved && error) ? <Notice tone="error">{tr(latest.error)}</Notice> : null}
      {latest.done && !latest.error ? <Notice tone="ok">{tr(latest.done)}</Notice> : null}
    </div>
  );
}
