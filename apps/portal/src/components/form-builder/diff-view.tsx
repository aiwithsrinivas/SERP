'use client';

import { useTranslations } from 'next-intl';
import { definitionDiff, diffIsEmpty } from '@serp/db/form-builder';
import { formFields, formText, type FormDefinition } from '@serp/db/forms';

/**
 * What changed between two versions of a form (field keys identify a question across versions): added, removed and
 * changed questions with the aspects that changed, and section changes. Used on the form record (Compare) and in the
 * publish confirmation.
 */
export function DiffView({ from, to, fromLabel, toLabel, locale, testId = 'form-diff' }: {
  from: FormDefinition; to: FormDefinition; fromLabel: string; toLabel: string; locale: string; testId?: string;
}) {
  const t = useTranslations('formBuilder.diff');
  const d = definitionDiff(from, to);
  const label = (key: string) => {
    const f = formFields(to).find((x) => x.key === key) ?? formFields(from).find((x) => x.key === key);
    return f ? `${formText(locale, f.label_en, f.label_te)} (${key})` : key;
  };
  const section = (key: string) => {
    const s = to.sections.find((x) => x.key === key) ?? from.sections.find((x) => x.key === key);
    return s ? formText(locale, s.title_en, s.title_te) : key;
  };
  if (diffIsEmpty(d)) return <p className="text-sm text-muted" data-testid={testId}>{t('none', { a: fromLabel, b: toLabel })}</p>;
  const list = (title: string, keys: string[], tone: string, name: (k: string) => string, id: string) => keys.length === 0 ? null : (
    <div className="grid gap-1" data-testid={`${testId}-${id}`}>
      <h4 className="text-sm font-semibold">{title}</h4>
      <ul className="fb-diff-list">
        {keys.map((k) => <li key={k}><span className="pill" data-tone={tone}>{title}</span> {name(k)}</li>)}
      </ul>
    </div>
  );
  return (
    <div className="grid gap-3" data-testid={testId}>
      <p className="text-sm text-muted">{t('between', { a: fromLabel, b: toLabel })}</p>
      {list(t('added'), d.added, 'ok', label, 'added')}
      {list(t('removed'), d.removed, 'bad', label, 'removed')}
      {d.changed.length > 0 ? (
        <div className="grid gap-1" data-testid={`${testId}-changed`}>
          <h4 className="text-sm font-semibold">{t('changed')}</h4>
          <ul className="fb-diff-list">
            {d.changed.map((c) => (
              <li key={c.key}><span className="pill" data-tone="info">{t('changed')}</span> {label(c.key)}: {c.aspects.map((a) => t(`aspects.${a}`)).join(', ')}</li>
            ))}
          </ul>
        </div>
      ) : null}
      {list(t('sectionsAdded'), d.sectionsAdded, 'ok', section, 'sections-added')}
      {list(t('sectionsRemoved'), d.sectionsRemoved, 'bad', section, 'sections-removed')}
      {list(t('sectionsRenamed'), d.sectionsRenamed, 'info', section, 'sections-renamed')}
      {d.noteChanged ? <p className="text-sm">{t('note')}</p> : null}
    </div>
  );
}
