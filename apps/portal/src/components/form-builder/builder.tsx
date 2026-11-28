'use client';

import Link from 'next/link';
import { useActionState, useEffect, useMemo, useRef, useState } from 'react';
import { useTranslations } from 'next-intl';
import {
  addField, addSection, BUILDER_FIELD_TYPES, definitionIssues, dependents, freeKey, issueTarget, moveField, moveSection, newField, removalImpact,
  removeField, removeSection, replaceField, replaceSection,
} from '@serp/db/form-builder';
import { formDefinitionSchema, formText, translationGaps, type FieldType, type FormDefinition, type FormField, type FormSection } from '@serp/db/forms';
import { discardDraftAction, saveDraftAction, type FormBuilderState } from '@/app/actions/form-builder';
import { Notice } from '@/components/notice';
import { submitWithoutReset } from '@/components/website/use-submit';
import { DiffView } from './diff-view';
import { FieldEditor, SectionEditor } from './field-editor';
import { VersionPreview } from './preview';

type Selection = { kind: 'field'; s: number; f: number } | { kind: 'section'; s: number } | null;

export interface BuilderProps {
  district: string;
  formKey: string;
  locale: string;
  version: { id: string; version: number; rowVersion: number; definition: FormDefinition; changeNote: string | null };
  /** The newest published version (for the diff and the impact of removed answered questions). */
  published: { version: number; definition: FormDefinition } | null;
  /** Submissions in this district that answered each question key (counts only). */
  answers: Record<string, number>;
  /** Question keys of earlier versions: their key is fixed (a new key would be a new question). */
  earlierKeys: string[];
}

/**
 * The form builder: an outline of sections and questions with move up / down buttons (keyboard accessible, no drag), an
 * editor opened under the chosen item, the problems and missing Telugu, a live preview with the real FormRenderer and test
 * answers, Save draft and Publish with a confirmation that shows the changes and the answered questions a version drops.
 * The definition rules are @serp/db/forms; the database checks every save again.
 */
export function FormBuilder({ district, formKey, locale, version, published, answers, earlierKeys }: BuilderProps) {
  const t = useTranslations('formBuilder.builder');
  const tp = useTranslations('formBuilder.publish');
  const tr = useTranslations();
  const [def, setDef] = useState<FormDefinition>(version.definition);
  const [sel, setSel] = useState<Selection>(null);
  const [dirty, setDirty] = useState(false);
  const [rowVersion, setRowVersion] = useState(version.rowVersion);
  const [changeNote, setChangeNote] = useState(version.changeNote ?? '');
  const [removing, setRemoving] = useState<{ s: number; f: number } | null>(null);
  const [publishOpen, setPublishOpen] = useState(false);
  const [confirmImpact, setConfirmImpact] = useState(false);
  const [discardOpen, setDiscardOpen] = useState(false);
  const [newType, setNewType] = useState<Record<number, FieldType>>({});
  const [notice, setNotice] = useState<string | null>(null);
  const [state, action, pending] = useActionState<FormBuilderState, FormData>(saveDraftAction, {});
  const [discardState, discard, discarding] = useActionState<FormBuilderState, FormData>(discardDraftAction, {});
  const lastAt = useRef(0);
  const locked = useMemo(() => new Set(earlierKeys), [earlierKeys]);

  useEffect(() => {
    if (!state.at || state.at === lastAt.current) return;
    lastAt.current = state.at;
    if (state.rowVersion) setRowVersion(state.rowVersion);
    if (state.done) setDirty(false);
  }, [state]);

  const issues = useMemo(() => definitionIssues(def), [def]);
  const valid = issues.length === 0;
  const parsed = useMemo(() => (valid ? formDefinitionSchema.parse(def) : null), [def, valid]);
  const gaps = useMemo(() => (parsed ? translationGaps(parsed) : []), [parsed]);
  const impact = useMemo(() => removalImpact(published?.definition ?? null, def, answers), [published, def, answers]);
  const tx = (en: string, te: string | null | undefined) => formText(locale, en, te);
  const all = def.sections.flatMap((s) => s.fields);
  const labelOf = (key: string) => {
    const f = all.find((x) => x.key === key);
    return f ? tx(f.label_en || key, f.label_te) : key;
  };

  const update = (next: FormDefinition) => { setDef(next); setDirty(true); setNotice(null); };
  const focusLater = (id: string) => requestAnimationFrame(() => document.getElementById(id)?.focus());
  const fieldId = (key: string, what: string) => `fb-f-${key}-${what}`;

  const onMoveField = (s: number, f: number, dir: -1 | 1) => {
    const key = def.sections[s]!.fields[f]!.key;
    const r = moveField(def, s, f, dir);
    if (r.def === def) return;
    update(r.def);
    if (sel?.kind === 'field' && sel.s === s && sel.f === f) setSel({ kind: 'field', s: r.at[0], f: r.at[1] });
    else setSel(null);
    setNotice(t('moved', { label: labelOf(key), n: r.at[1] + 1, section: r.at[0] + 1 }));
    focusLater(fieldId(key, dir < 0 ? 'up' : 'down'));
  };
  const onMoveSection = (s: number, dir: -1 | 1) => {
    const key = def.sections[s]!.key;
    const next = moveSection(def, s, dir);
    if (next === def) return;
    update(next);
    setSel(null);
    setNotice(t('sectionMoved', { n: s + dir + 1 }));
    focusLater(`fb-s-${key}-${dir < 0 ? 'up' : 'down'}`);
  };
  const doRemove = (s: number, f: number) => {
    const key = def.sections[s]!.fields[f]!.key;
    const r = removeField(def, s, f);
    update(r.def);
    setSel(null);
    setRemoving(null);
    setNotice(r.clearedConditions.length > 0 ? t('removedWithConditions', { label: labelOf(key), list: r.clearedConditions.map(labelOf).join(', ') })
      : t('removed', { label: labelOf(key) }));
    focusLater(`fb-add-${s}`);
  };
  const askRemove = (s: number, f: number) => {
    const key = def.sections[s]!.fields[f]!.key;
    if ((answers[key] ?? 0) > 0 || dependents(def, key).length > 0) setRemoving({ s, f });
    else doRemove(s, f);
  };
  const onAddField = (s: number) => {
    const type = newType[s] ?? 'text';
    const key = freeKey(def, type === 'yes_no' ? 'question' : type, earlierKeys);
    const field = newField(type, key, { en: t('newQuestion'), te: '' }, (n) => ({ en: t('newOption', { n }), te: '' }));
    const clean = JSON.parse(JSON.stringify(field, (k, v) => (k.endsWith('_te') && v === '' ? undefined : v))) as FormField;
    update(addField(def, s, clean));
    const f = def.sections[s]!.fields.length;
    setSel({ kind: 'field', s, f });
    focusLater(`fb-e-${key}-len`);
  };
  const onAddSection = () => {
    const key = freeKey(def, 'section');
    const fkey = freeKey(def, 'question', earlierKeys);
    const section: FormSection = { key, title_en: t('newSection', { n: def.sections.length + 1 }),
      fields: [{ key: fkey, type: 'yes_no', label_en: t('newQuestion') }] };
    update(addSection(def, section));
    setSel({ kind: 'section', s: def.sections.length });
    focusLater(`fb-e-s${def.sections.length}-ten`);
  };
  const onRemoveSection = (s: number) => {
    const r = removeSection(def, s);
    if (r.def === def) return;
    update(r.def);
    setSel(null);
    setNotice(t('sectionRemoved'));
  };

  const issueText = (path: string, message: string) => {
    const tgt = issueTarget(path);
    const last = path.split('.').pop() ?? '';
    const what = message.includes('earlier field') || last === 'show_if' || path.includes('show_if') ? 'condition'
      : message.includes('unique') ? 'unique'
        : ['min', 'max', 'decimals', 'max_length', 'min_choices', 'max_choices'].includes(last) || message.includes('above') || message.includes('whole') ? 'limits'
          : path.includes('options') ? 'options'
            : last === 'key' || last === 'value' ? 'key'
              : last.startsWith('label') || last.startsWith('title') ? 'text' : 'generic';
    const where = !tgt ? t('issueWhereForm')
      : tgt.field === null ? t('issueWhereSection', { n: tgt.section + 1 })
        : labelOf(def.sections[tgt.section]?.fields[tgt.field]?.key ?? '');
    return { where, what: t(`issue.${what}`), tgt };
  };
  const gapText = (path: string) => {
    const parts = path.split('.');
    if (parts[0] === 'note') return t('gap.note');
    if (parts[0] === 'sections') {
      const s = def.sections.findIndex((x) => x.key === parts[1]);
      return t(`gap.section_${parts[2]}`, { n: s + 1 });
    }
    const label = labelOf(parts[1] ?? '');
    return parts[2] === 'options' ? t('gap.option', { label, option: parts[3] ?? '' }) : t(`gap.field_${parts[2]}`, { label });
  };
  const goTo = (tgt: { section: number; field: number | null } | null, key?: string) => {
    if (key) {
      const s = def.sections.findIndex((x) => x.fields.some((f) => f.key === key));
      const f = s >= 0 ? def.sections[s]!.fields.findIndex((x) => x.key === key) : -1;
      if (f >= 0) { setSel({ kind: 'field', s, f }); focusLater(`fb-e-${key}-lte`); }
      return;
    }
    if (!tgt) return;
    if (tgt.field === null) { setSel({ kind: 'section', s: tgt.section }); focusLater(`fb-e-s${tgt.section}-ten`); }
    else { setSel({ kind: 'field', s: tgt.section, f: tgt.field }); focusLater(`fb-e-${def.sections[tgt.section]?.fields[tgt.field]?.key}-len`); }
  };
  const sectionOfGap = (path: string) => {
    const parts = path.split('.');
    if (parts[0] === 'sections') return { tgt: { section: def.sections.findIndex((x) => x.key === parts[1]), field: null }, key: undefined };
    if (parts[0] === 'fields') return { tgt: null, key: parts[1] };
    return { tgt: null, key: undefined };
  };

  const canPublish = valid && gaps.length === 0 && (impact.length === 0 || confirmImpact);
  const removingField = removing ? def.sections[removing.s]?.fields[removing.f] : undefined;

  return (
    <div className="fb-builder" data-testid="form-builder">
      <div className="fb-main grid gap-4">
        <form onSubmit={submitWithoutReset(action)} className="card fb-bar" noValidate data-testid="builder-save" aria-label={t('saveBar')}>
          <input type="hidden" name="district" value={district} />
          <input type="hidden" name="key" value={formKey} />
          <input type="hidden" name="versionId" value={version.id} />
          <input type="hidden" name="rowVersion" value={String(rowVersion)} />
          <input type="hidden" name="definition" value={JSON.stringify(def)} />
          <input type="hidden" name="confirmRemoved" value={confirmImpact ? 'yes' : 'no'} />
          <div className="grid gap-1.5">
            <label htmlFor="fb-change-note" className="text-sm font-medium">{t('changeNote')}</label>
            <input id="fb-change-note" name="changeNote" className="input" maxLength={500} autoComplete="off" value={changeNote}
              onChange={(e) => { setChangeNote(e.target.value); setDirty(true); }} />
          </div>
          <div className="flex flex-wrap items-center gap-2">
            <button type="submit" name="intent" value="save" className="btn btn-primary" disabled={pending || !valid} aria-busy={pending}
              data-testid="save-draft">{t('save')}</button>
            <button type="button" className="btn btn-ghost" onClick={() => setPublishOpen((o) => !o)} aria-expanded={publishOpen}
              aria-controls="fb-publish" data-testid="open-publish">{t('publish')}</button>
            <span className="text-sm text-muted" role="status" data-testid="save-status">{dirty ? t('unsaved') : t('saved')}</span>
          </div>
          {state.error ? (
            <Notice tone="error">{tr(state.error)}{state.detail ? <> <span className="text-muted">({state.detail})</span></> : null}</Notice>
          ) : state.done && !dirty ? <Notice tone="ok">{tr(state.done)}</Notice> : null}

          {publishOpen ? (
            <section id="fb-publish" className="fb-publish grid gap-3" aria-labelledby="fb-publish-title" data-testid="publish-panel">
              <h2 id="fb-publish-title" className="font-semibold">{tp('title', { v: version.version })}</h2>
              <p className="text-sm text-muted">{tp('note')}</p>
              {published && parsed ? (
                <DiffView from={published.definition} to={parsed} locale={locale} testId="publish-diff"
                  fromLabel={tp('versionLabel', { v: published.version })} toLabel={tp('versionLabel', { v: version.version })} />
              ) : <p className="text-sm">{tp('first')}</p>}
              {impact.length > 0 ? (
                <div className="grid gap-2" data-testid="publish-impact">
                  <h3 className="text-sm font-semibold">{tp('impact')}</h3>
                  <ul className="fb-error-list">
                    {impact.map((i) => <li key={i.key}>{tp('impactItem', { label: i.key, n: i.answers, kind: tp(`kind.${i.kind}`) })}</li>)}
                  </ul>
                  <label className="fb-choice">
                    <input type="checkbox" checked={confirmImpact} onChange={(e) => setConfirmImpact(e.target.checked)} data-testid="confirm-impact" />
                    <span className="text-sm">{tp('confirmImpact')}</span>
                  </label>
                </div>
              ) : null}
              {!valid ? <p className="field-error">{tp('issuesBlock')}</p> : gaps.length > 0 ? <p className="field-error">{tp('gapsBlock')}</p> : null}
              {state.error === 'formBuilder.errors.confirm_removed' && state.removed?.length
                ? <p className="field-error">{tp('confirmNeeded', { list: state.removed.join(', ') })}</p> : null}
              <div className="flex flex-wrap gap-2">
                <button type="submit" name="intent" value="publish" className="btn btn-primary" disabled={pending || !canPublish} aria-busy={pending}
                  data-testid="publish-confirm">{tp('yes', { v: version.version })}</button>
                <button type="button" className="btn btn-ghost" onClick={() => setPublishOpen(false)}>{tp('cancel')}</button>
              </div>
            </section>
          ) : null}
        </form>

        <p className="sr-only" role="status" aria-live="polite">{notice ?? ''}</p>
        {notice ? <p className="text-sm text-muted" aria-hidden="true">{notice}</p> : null}

        <section className="card grid gap-2 p-4" aria-labelledby="fb-issues-title" data-testid="builder-issues">
          <h2 id="fb-issues-title" className="font-semibold">{t('issuesTitle')}</h2>
          {issues.length === 0 && gaps.length === 0 ? <p className="text-sm text-muted">{t('noIssues')}</p> : null}
          {issues.length > 0 ? (
            <ul className="fb-error-list" data-testid="issue-list">
              {issues.slice(0, 20).map((i, n) => {
                const x = issueText(i.path, i.message);
                return <li key={n}><strong>{x.where}</strong>: {x.what} {x.tgt ? <button type="button" className="link" onClick={() => goTo(x.tgt)}>{t('goTo')}</button> : null}</li>;
              })}
            </ul>
          ) : null}
          {gaps.length > 0 ? (
            <div className="grid gap-1" data-testid="gap-list">
              <p className="text-sm font-medium">{t('gapsTitle', { n: gaps.length })}</p>
              <ul className="fb-error-list">
                {gaps.slice(0, 20).map((g) => {
                  const where = sectionOfGap(g);
                  return <li key={g}>{gapText(g)} <button type="button" className="link" onClick={() => goTo(where.tgt, where.key)}>{t('goTo')}</button></li>;
                })}
              </ul>
            </div>
          ) : null}
        </section>

        <section className="grid gap-3" aria-labelledby="fb-outline-title">
          <h2 id="fb-outline-title" className="text-lg font-semibold">{t('outline')}</h2>
          <ol className="fb-sections" data-testid="builder-outline">
            {def.sections.map((section, s) => {
              const sTitle = tx(section.title_en || t('untitled'), section.title_te);
              const sOpen = sel?.kind === 'section' && sel.s === s;
              return (
                <li key={`${section.key}-${s}`} className="card fb-section" data-testid="builder-section" data-key={section.key}>
                  <div className="fb-item-head">
                    <h3 className="font-semibold">{t('sectionN', { n: s + 1 })}: {sTitle}</h3>
                    <div className="fb-row-actions">
                      <button type="button" id={`fb-s-${section.key}-up`} className="btn btn-ghost btn-sm" disabled={s === 0}
                        onClick={() => onMoveSection(s, -1)} aria-label={t('sectionUpOf', { label: sTitle })}>↑</button>
                      <button type="button" id={`fb-s-${section.key}-down`} className="btn btn-ghost btn-sm" disabled={s === def.sections.length - 1}
                        onClick={() => onMoveSection(s, 1)} aria-label={t('sectionDownOf', { label: sTitle })}>↓</button>
                      <button type="button" className="btn btn-ghost btn-sm" aria-expanded={sOpen} onClick={() => setSel(sOpen ? null : { kind: 'section', s })}
                        aria-label={t('sectionEditOf', { label: sTitle })}>{sOpen ? t('close') : t('edit')}</button>
                      <button type="button" className="btn btn-ghost btn-sm" disabled={def.sections.length <= 1} onClick={() => onRemoveSection(s)}
                        aria-label={t('sectionRemoveOf', { label: sTitle })}>{t('remove')}</button>
                    </div>
                  </div>
                  {sOpen ? <SectionEditor section={section} idBase={`fb-e-s${s}`}
                    onChange={(next) => update(replaceSection(def, s, next))} /> : null}
                  <ol className="fb-fields">
                    {section.fields.map((field, f) => {
                      const label = tx(field.label_en || t('untitled'), field.label_te);
                      const open = sel?.kind === 'field' && sel.s === s && sel.f === f;
                      const first = s === 0 && f === 0;
                      const last = s === def.sections.length - 1 && f === section.fields.length - 1;
                      const n = answers[field.key] ?? 0;
                      return (
                        <li key={`${field.key}-${f}`} className="fb-field" data-testid="builder-field" data-key={field.key} data-open={open ? 'true' : undefined}>
                          <div className="fb-item-head">
                            <div className="grid gap-1">
                              <span className="font-medium">{label}</span>
                              <span className="flex flex-wrap gap-1.5 text-xs">
                                <span className="pill">{t(`types.${field.type}`)}</span>
                                {field.required ? <span className="pill" data-tone="info">{t('required')}</span> : null}
                                {field.show_if ? <span className="pill" data-tone="warn">{t('conditional', { label: labelOf(field.show_if.field) })}</span> : null}
                                {n > 0 ? <span className="pill" data-tone="muted">{t('answered', { n })}</span> : null}
                              </span>
                            </div>
                            <div className="fb-row-actions">
                              <button type="button" id={fieldId(field.key, 'up')} className="btn btn-ghost btn-sm" disabled={first}
                                onClick={() => onMoveField(s, f, -1)} aria-label={t('upOf', { label })}>↑</button>
                              <button type="button" id={fieldId(field.key, 'down')} className="btn btn-ghost btn-sm" disabled={last}
                                onClick={() => onMoveField(s, f, 1)} aria-label={t('downOf', { label })}>↓</button>
                              <button type="button" className="btn btn-ghost btn-sm" aria-expanded={open} data-testid="field-edit"
                                onClick={() => setSel(open ? null : { kind: 'field', s, f })} aria-label={t('editOf', { label })}>{open ? t('close') : t('edit')}</button>
                              <button type="button" className="btn btn-ghost btn-sm" data-testid="field-remove"
                                disabled={section.fields.length <= 1 && def.sections.length <= 1}
                                onClick={() => askRemove(s, f)} aria-label={t('removeOf', { label })}>{t('remove')}</button>
                            </div>
                          </div>
                          {removing && removing.s === s && removing.f === f && removingField ? (
                            <div className="fb-confirm" role="group" aria-label={t('removeOf', { label })} data-testid="remove-confirm">
                              {n > 0 ? <p className="text-sm">{t('removeImpact', { n })}</p> : null}
                              {dependents(def, field.key).length > 0
                                ? <p className="text-sm">{t('removeDependents', { list: dependents(def, field.key).map(labelOf).join(', ') })}</p> : null}
                              <div className="flex flex-wrap gap-2">
                                <button type="button" className="btn btn-danger btn-sm" onClick={() => doRemove(s, f)} data-testid="remove-yes">{t('removeYes')}</button>
                                <button type="button" className="btn btn-ghost btn-sm" onClick={() => setRemoving(null)}>{t('removeNo')}</button>
                              </div>
                            </div>
                          ) : null}
                          {open ? <FieldEditor def={def} field={field} idBase={`fb-e-${field.key}`} keyLocked={locked.has(field.key)} locale={locale}
                            onChange={(next) => update(replaceField(def, s, f, next))} /> : null}
                        </li>
                      );
                    })}
                  </ol>
                  <div className="fb-add">
                    <label htmlFor={`fb-type-${s}`} className="text-sm">{t('questionType')}</label>
                    <select id={`fb-type-${s}`} className="input fb-select" value={newType[s] ?? 'text'}
                      onChange={(e) => setNewType((m) => ({ ...m, [s]: e.target.value as FieldType }))}>
                      {BUILDER_FIELD_TYPES.map((x) => <option key={x} value={x}>{t(`types.${x}`)}</option>)}
                    </select>
                    <button type="button" id={`fb-add-${s}`} className="btn btn-ghost btn-sm" onClick={() => onAddField(s)} data-testid="add-question"
                      aria-label={t('addQuestionTo', { section: sTitle })}>{t('addQuestion')}</button>
                  </div>
                </li>
              );
            })}
          </ol>
          <button type="button" className="btn btn-ghost w-fit" onClick={onAddSection} disabled={def.sections.length >= 30}>{t('addSection')}</button>
        </section>

        <section className="card grid gap-2 p-4" aria-labelledby="fb-discard-title">
          <h2 id="fb-discard-title" className="text-sm font-semibold">{t('discardTitle')}</h2>
          {!discardOpen ? (
            <button type="button" className="btn btn-ghost btn-sm w-fit" onClick={() => setDiscardOpen(true)}>{t('discard')}</button>
          ) : (
            <form onSubmit={submitWithoutReset(discard)} className="fb-confirm" data-testid="discard-confirm">
              <input type="hidden" name="district" value={district} />
              <input type="hidden" name="key" value={formKey} />
              <input type="hidden" name="versionId" value={version.id} />
              <input type="hidden" name="rowVersion" value={String(rowVersion)} />
              <p className="text-sm">{t('discardConfirm', { v: version.version })}</p>
              <div className="flex flex-wrap gap-2">
                <button type="submit" className="btn btn-danger btn-sm" disabled={discarding} aria-busy={discarding}>{t('discardYes')}</button>
                <button type="button" className="btn btn-ghost btn-sm" onClick={() => setDiscardOpen(false)}>{t('removeNo')}</button>
              </div>
              {discardState.error ? <Notice tone="error">{tr(discardState.error)}</Notice> : null}
            </form>
          )}
          <p className="text-xs text-muted"><Link href={`/d/${district}/forms/${encodeURIComponent(formKey)}`} className="link">{t('backToForm')}</Link></p>
        </section>
      </div>

      <aside className="fb-side card grid gap-3 p-4" aria-labelledby="fb-preview-title">
        <h2 id="fb-preview-title" className="font-semibold">{t('previewTitle')}</h2>
        <p className="text-sm text-muted">{t('previewIntro')}</p>
        {parsed ? <VersionPreview definition={parsed} locale={locale} district={district} testId="builder-preview" />
          : <Notice tone="warn">{t('previewInvalid')}</Notice>}
      </aside>
    </div>
  );
}
