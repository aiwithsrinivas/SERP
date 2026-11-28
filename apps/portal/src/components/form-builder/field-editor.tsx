'use client';

import { useEffect, useState } from 'react';
import { useTranslations } from 'next-intl';
import { BUILDER_FIELD_TYPES, buildCondition, DEF_KEY, earlierFields, newField } from '@serp/db/form-builder';
import { conditionOp, formText, type ConditionOp, type FieldType, type FormDefinition, type FormField, type FormSection } from '@serp/db/forms';

type Loose = Record<string, unknown>;

/** Sets an optional text property: blank removes it (the definition refuses empty strings). */
function withText<T extends Loose>(o: T, prop: string, value: string, required = false): T {
  const next = { ...o } as Loose;
  if (value.trim() === '' && !required) delete next[prop];
  else next[prop] = value;
  return next as T;
}

/** A number input that keeps what is typed and reports a number (or nothing) when it parses. */
function NumberInput({ id, label, value, onChange, whole = false, hint }: {
  id: string; label: string; value: number | undefined; onChange: (v: number | undefined) => void; whole?: boolean; hint?: string;
}) {
  const [text, setText] = useState(value === undefined ? '' : String(value));
  useEffect(() => { setText((t) => (Number(t) === value && t.trim() !== '' ? t : value === undefined ? '' : String(value))); }, [value]);
  const bad = text.trim() !== '' && (!Number.isFinite(Number(text)) || (whole && !Number.isInteger(Number(text))));
  return (
    <div className="grid gap-1.5">
      <label htmlFor={id} className="text-sm font-medium">{label}</label>
      <input id={id} className="input fb-num tabular" inputMode={whole ? 'numeric' : 'decimal'} value={text} aria-invalid={bad ? true : undefined}
        aria-describedby={hint ? `${id}-hint` : undefined}
        onChange={(e) => {
          setText(e.target.value);
          const v = e.target.value.trim();
          if (v === '') onChange(undefined);
          else if (Number.isFinite(Number(v)) && (!whole || Number.isInteger(Number(v)))) onChange(Number(v));
        }} />
      {hint ? <p id={`${id}-hint`} className="text-xs text-muted">{hint}</p> : null}
    </div>
  );
}

function TextInput({ id, label, value, onChange, lang, area = false, max, required = false, hint, invalid, readOnly = false }: {
  id: string; label: string; value: string | null | undefined; onChange: (v: string) => void; lang: 'en' | 'te'; area?: boolean; max: number;
  required?: boolean; hint?: string; invalid?: boolean; readOnly?: boolean;
}) {
  const common = {
    id, className: 'input', value: value ?? '', maxLength: max, lang, readOnly, 'aria-required': required ? true : undefined,
    'aria-invalid': invalid ? true : undefined, 'aria-describedby': hint ? `${id}-hint` : undefined,
  } as const;
  return (
    <div className="grid gap-1.5">
      <label htmlFor={id} className="text-sm font-medium">{label}</label>
      {area ? <textarea {...common} rows={2} onChange={(e) => onChange(e.target.value)} />
        : <input {...common} autoComplete="off" onChange={(e) => onChange(e.target.value)} />}
      {hint ? <p id={`${id}-hint`} className="text-xs text-muted">{hint}</p> : null}
    </div>
  );
}

/** Section title and description (te + en) and its key. */
export function SectionEditor({ section, idBase, onChange }: { section: FormSection; idBase: string; onChange: (s: FormSection) => void }) {
  const t = useTranslations('formBuilder.builder');
  const set = (prop: string, v: string, required = false) => onChange(withText(section as unknown as Loose, prop, v, required) as unknown as FormSection);
  return (
    <div className="fb-editor" data-testid="section-editor">
      <div className="fb-grid">
        <TextInput id={`${idBase}-ten`} label={t('sectionTitleEn')} value={section.title_en} lang="en" max={200} required onChange={(v) => set('title_en', v, true)}
          invalid={section.title_en.trim() === ''} />
        <TextInput id={`${idBase}-tte`} label={t('sectionTitleTe')} value={section.title_te} lang="te" max={200} onChange={(v) => set('title_te', v)} />
        <TextInput id={`${idBase}-den`} label={t('sectionDescEn')} value={section.description_en} lang="en" max={500} area onChange={(v) => set('description_en', v)} />
        <TextInput id={`${idBase}-dte`} label={t('sectionDescTe')} value={section.description_te} lang="te" max={500} area onChange={(v) => set('description_te', v)} />
      </div>
      <TextInput id={`${idBase}-key`} label={t('sectionKey')} value={section.key} lang="en" max={40} hint={t('keyHint')}
        invalid={!DEF_KEY.test(section.key)} onChange={(v) => onChange({ ...section, key: v.toLowerCase() })} />
    </div>
  );
}

/** Options of a single or multiple choice question: code, te + en label, move up / down, remove, add. */
function OptionsEditor({ field, idBase, onChange }: { field: Extract<FormField, { options: unknown }>; idBase: string; onChange: (f: FormField) => void }) {
  const t = useTranslations('formBuilder.builder');
  const opts = field.options;
  const set = (i: number, o: (typeof opts)[number]) => onChange({ ...field, options: opts.map((x, n) => (n === i ? o : x)) });
  const move = (i: number, d: -1 | 1) => {
    const j = i + d;
    if (j < 0 || j >= opts.length) return;
    const next = [...opts];
    [next[i], next[j]] = [next[j]!, next[i]!];
    onChange({ ...field, options: next });
    requestAnimationFrame(() => document.getElementById(`${idBase}-o${j}-${d < 0 ? 'up' : 'down'}`)?.focus());
  };
  const add = () => {
    const used = new Set(opts.map((o) => o.value));
    let n = opts.length + 1;
    while (used.has(`option_${n}`)) n++;
    onChange({ ...field, options: [...opts, { value: `option_${n}`, label_en: t('newOption', { n }) }] });
  };
  return (
    <fieldset className="fb-options" data-testid="options-editor">
      <legend className="text-sm font-medium">{t('options')}</legend>
      <ol className="grid gap-3">
        {opts.map((o, i) => {
          const name = o.label_en || o.value;
          return (
            <li key={i} className="fb-option" data-testid="option-row">
              <TextInput id={`${idBase}-o${i}-en`} label={t('optionEn')} value={o.label_en} lang="en" max={200} required invalid={o.label_en.trim() === ''}
                onChange={(v) => set(i, withText(o as Loose, 'label_en', v, true) as typeof o)} />
              <TextInput id={`${idBase}-o${i}-te`} label={t('optionTe')} value={o.label_te} lang="te" max={200}
                onChange={(v) => set(i, withText(o as Loose, 'label_te', v) as typeof o)} />
              <TextInput id={`${idBase}-o${i}-value`} label={t('optionValue')} value={o.value} lang="en" max={40} invalid={!DEF_KEY.test(o.value)}
                onChange={(v) => set(i, { ...o, value: v.toLowerCase() })} />
              <div className="fb-row-actions">
                <button type="button" id={`${idBase}-o${i}-up`} className="btn btn-ghost btn-sm" onClick={() => move(i, -1)} disabled={i === 0}
                  aria-label={t('upOf', { label: name })}>↑</button>
                <button type="button" id={`${idBase}-o${i}-down`} className="btn btn-ghost btn-sm" onClick={() => move(i, 1)} disabled={i === opts.length - 1}
                  aria-label={t('downOf', { label: name })}>↓</button>
                <button type="button" className="btn btn-ghost btn-sm" onClick={() => onChange({ ...field, options: opts.filter((_, n) => n !== i) })}
                  disabled={opts.length <= 1} aria-label={t('removeOf', { label: name })}>{t('remove')}</button>
              </div>
            </li>
          );
        })}
      </ol>
      <button type="button" className="btn btn-ghost btn-sm w-fit" onClick={add} disabled={opts.length >= 50}>{t('addOption')}</button>
    </fieldset>
  );
}

/** "Show this question only when …": a controlling earlier question, equals / not equals / one of, the value(s). */
function ConditionEditor({ def, field, idBase, locale, onChange }: {
  def: FormDefinition; field: FormField; idBase: string; locale: string; onChange: (f: FormField) => void;
}) {
  const t = useTranslations('formBuilder.builder');
  const tf = useTranslations('forms');
  const candidates = earlierFields(def, field.key).filter((f) => f.type !== 'multi_select');
  const c = field.show_if;
  const op: ConditionOp = c ? conditionOp(c) : 'equals';
  const values: string[] = !c ? [] : 'in' in c ? c.in.map(String) : [String('equals' in c ? c.equals : c.not_equals)];
  const control = c ? candidates.find((f) => f.key === c.field) : undefined;
  const without = () => { const next = { ...field } as Loose; delete next.show_if; onChange(next as FormField); };
  const write = (ctl: FormField, o: ConditionOp, v: string[]) => {
    const cond = buildCondition(ctl, o, v);
    if (cond) onChange({ ...field, show_if: cond });
    // Nothing chosen yet: kept as an incomplete condition so the problems list asks for a value (never saved like this).
    else onChange({ ...field, show_if: o === 'in' ? { field: ctl.key, in: [] } : { field: ctl.key, [o]: null } } as unknown as FormField);
  };
  const defaultValue = (ctl: FormField): string[] => (ctl.type === 'yes_no' ? ['true'] : ctl.type === 'select' ? [ctl.options[0]?.value ?? ''] : ['']);
  if (candidates.length === 0) return <p className="text-sm text-muted">{t('noEarlier')}</p>;
  const choices = control?.type === 'yes_no' ? [{ value: 'true', label: tf('yes') }, { value: 'false', label: tf('no') }]
    : control?.type === 'select' ? control.options.map((o) => ({ value: o.value, label: formText(locale, o.label_en, o.label_te) })) : null;
  return (
    <fieldset className="fb-condition" data-testid="condition-editor">
      <legend className="text-sm font-medium">{t('condition')}</legend>
      <label className="fb-choice">
        <input type="checkbox" checked={Boolean(c)} data-testid="condition-on"
          onChange={(e) => (e.target.checked ? write(candidates[candidates.length - 1]!, 'equals', defaultValue(candidates[candidates.length - 1]!)) : without())} />
        <span className="text-sm">{t('conditionOn')}</span>
      </label>
      {c ? (
        <div className="fb-grid">
          <div className="grid gap-1.5">
            <label htmlFor={`${idBase}-cf`} className="text-sm font-medium">{t('conditionField')}</label>
            <select id={`${idBase}-cf`} className="input" value={c.field} onChange={(e) => {
              const ctl = candidates.find((f) => f.key === e.target.value);
              if (ctl) write(ctl, op, defaultValue(ctl));
            }}>
              {!control ? <option value={c.field}>{c.field}</option> : null}
              {candidates.map((f) => <option key={f.key} value={f.key}>{formText(locale, f.label_en, f.label_te)}</option>)}
            </select>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor={`${idBase}-co`} className="text-sm font-medium">{t('conditionOp')}</label>
            <select id={`${idBase}-co`} className="input" value={op} onChange={(e) => control && write(control, e.target.value as ConditionOp, values)}>
              {(['equals', 'not_equals', 'in'] as const).map((o) => <option key={o} value={o}>{t(`ops.${o}`)}</option>)}
            </select>
          </div>
          {control && choices ? (
            op === 'in' ? (
              <fieldset className="grid gap-1">
                <legend className="text-sm font-medium">{t('conditionValues')}</legend>
                {choices.map((ch) => (
                  <label key={ch.value} className="fb-choice">
                    <input type="checkbox" checked={values.includes(ch.value)}
                      onChange={(e) => write(control, 'in', e.target.checked ? [...values, ch.value] : values.filter((v) => v !== ch.value))} />
                    <span className="text-sm">{ch.label}</span>
                  </label>
                ))}
              </fieldset>
            ) : (
              <div className="grid gap-1.5">
                <label htmlFor={`${idBase}-cv`} className="text-sm font-medium">{t('conditionValue')}</label>
                <select id={`${idBase}-cv`} className="input" value={values[0] ?? ''} onChange={(e) => write(control, op, [e.target.value])}>
                  {choices.map((ch) => <option key={ch.value} value={ch.value}>{ch.label}</option>)}
                </select>
              </div>
            )
          ) : control ? (
            <TextInput id={`${idBase}-cv`} label={op === 'in' ? t('conditionValuesText') : t('conditionValue')} value={values.join(', ')} lang="en" max={500}
              onChange={(v) => write(control, op, op === 'in' ? v.split(',') : [v])} />
          ) : null}
        </div>
      ) : null}
    </fieldset>
  );
}

/** Everything about one question: key, type, te + en question and help, required, limits per type, options, condition. */
export function FieldEditor({ def, field, idBase, keyLocked, locale, onChange }: {
  def: FormDefinition; field: FormField; idBase: string; keyLocked: boolean; locale: string; onChange: (f: FormField) => void;
}) {
  const t = useTranslations('formBuilder.builder');
  const f = field as Loose;
  const set = (prop: string, v: string, required = false) => onChange(withText(f, prop, v, required) as FormField);
  const num = (prop: string) => (v: number | undefined) => {
    const next = { ...f };
    if (v === undefined) delete next[prop]; else next[prop] = v;
    onChange(next as FormField);
  };
  const changeType = (type: FieldType) => {
    const fresh = newField(type, field.key, { en: field.label_en, te: field.label_te ?? '' }, (n) => ({ en: t('newOption', { n }), te: '' })) as Loose;
    for (const p of ['label_te', 'help_en', 'help_te', 'required', 'show_if'] as const) {
      if (f[p] !== undefined) fresh[p] = f[p]; else delete fresh[p];
    }
    if (!field.label_te) delete fresh.label_te;
    if ((type === 'select' || type === 'multi_select') && (field.type === 'select' || field.type === 'multi_select')) fresh.options = field.options;
    for (const o of (fresh.options as Loose[] | undefined) ?? []) if (!o.label_te) delete o.label_te;
    onChange(fresh as FormField);
  };
  return (
    <div className="fb-editor" data-testid="field-editor">
      <div className="fb-grid">
        <div className="grid gap-1.5">
          <label htmlFor={`${idBase}-type`} className="text-sm font-medium">{t('type')}</label>
          <select id={`${idBase}-type`} className="input" value={field.type} onChange={(e) => changeType(e.target.value as FieldType)}>
            {BUILDER_FIELD_TYPES.map((x) => <option key={x} value={x}>{t(`types.${x}`)}</option>)}
          </select>
        </div>
        <TextInput id={`${idBase}-key`} label={t('key')} value={field.key} lang="en" max={40} hint={keyLocked ? t('keyLocked') : t('keyHint')}
          invalid={!DEF_KEY.test(field.key)} readOnly={keyLocked} onChange={(v) => { if (!keyLocked) onChange({ ...field, key: v.toLowerCase() }); }} />
      </div>
      <div className="fb-grid">
        <TextInput id={`${idBase}-len`} label={t('labelEn')} value={field.label_en} lang="en" max={300} required invalid={field.label_en.trim() === ''}
          onChange={(v) => set('label_en', v, true)} />
        <TextInput id={`${idBase}-lte`} label={t('labelTe')} value={field.label_te} lang="te" max={300} onChange={(v) => set('label_te', v)} />
        <TextInput id={`${idBase}-hen`} label={t('helpEn')} value={field.help_en} lang="en" max={500} area onChange={(v) => set('help_en', v)} />
        <TextInput id={`${idBase}-hte`} label={t('helpTe')} value={field.help_te} lang="te" max={500} area onChange={(v) => set('help_te', v)} />
      </div>
      <label className="fb-choice">
        <input type="checkbox" checked={Boolean(field.required)} data-testid="field-required"
          onChange={(e) => { const next = { ...f }; if (e.target.checked) next.required = true; else delete next.required; onChange(next as FormField); }} />
        <span className="text-sm">{t('requiredLabel')}</span>
      </label>
      {field.type === 'text' ? (
        <div className="fb-grid"><NumberInput id={`${idBase}-maxlen`} label={t('maxLength')} value={field.max_length} whole onChange={num('max_length')} hint={t('maxLengthHint')} /></div>
      ) : null}
      {field.type === 'number' || field.type === 'count' ? (
        <div className="fb-grid">
          <NumberInput id={`${idBase}-min`} label={t('min')} value={field.min} whole={field.type === 'count'} onChange={num('min')} />
          <NumberInput id={`${idBase}-max`} label={t('max')} value={field.max} whole={field.type === 'count'} onChange={num('max')} />
          {field.type === 'number' ? <NumberInput id={`${idBase}-dec`} label={t('decimals')} value={field.decimals} whole onChange={num('decimals')} hint={t('decimalsHint')} /> : null}
          <TextInput id={`${idBase}-uen`} label={t('unitEn')} value={field.unit_en} lang="en" max={30} onChange={(v) => set('unit_en', v)} />
          <TextInput id={`${idBase}-ute`} label={t('unitTe')} value={field.unit_te} lang="te" max={30} onChange={(v) => set('unit_te', v)} />
        </div>
      ) : null}
      {field.type === 'date' ? (
        <label className="fb-choice">
          <input type="checkbox" checked={Boolean(field.not_future)}
            onChange={(e) => { const next = { ...f }; if (e.target.checked) next.not_future = true; else delete next.not_future; onChange(next as FormField); }} />
          <span className="text-sm">{t('notFuture')}</span>
        </label>
      ) : null}
      {field.type === 'select' || field.type === 'multi_select' ? <OptionsEditor field={field} idBase={idBase} onChange={onChange} /> : null}
      {field.type === 'multi_select' ? (
        <div className="fb-grid">
          <NumberInput id={`${idBase}-minc`} label={t('minChoices')} value={field.min_choices} whole onChange={num('min_choices')} />
          <NumberInput id={`${idBase}-maxc`} label={t('maxChoices')} value={field.max_choices} whole onChange={num('max_choices')} />
        </div>
      ) : null}
      <ConditionEditor def={def} field={field} idBase={idBase} locale={locale} onChange={onChange} />
    </div>
  );
}
