import { getTranslations } from 'next-intl/server';
import { fieldChanges, valueText } from '@/lib/audit-view';

/**
 * The field-level before / after of one audit event (server component). Masked values arrive as "[masked]" from the
 * database (audit.masked_fields) and are shown as they are. Long values wrap; the table scrolls on phones (focusable).
 */
export async function DiffTable({ action, before, after, label }: {
  action: string; before: Record<string, unknown> | null; after: Record<string, unknown> | null; label: string;
}) {
  const t = await getTranslations('audit.diff');
  const changes = fieldChanges(action, before, after);
  if (changes.length === 0) return <p className="text-sm text-muted" data-testid="audit-diff-empty">{t('none')}</p>;
  const cell = (v: unknown) => {
    const s = valueText(v);
    return s === '' ? <span className="text-muted">{t('empty')}</span> : <span className="au-value">{s}</span>;
  };
  return (
    <div className="table-wrap au-diff" tabIndex={0} role="region" aria-label={label}>
      <table className="data-table" data-testid="audit-diff">
        <caption className="sr-only">{t('caption')}</caption>
        <thead>
          <tr><th scope="col">{t('field')}</th><th scope="col">{t('before')}</th><th scope="col">{t('after')}</th></tr>
        </thead>
        <tbody>
          {changes.map((c) => (
            <tr key={c.field} data-field={c.field} data-kind={c.kind}>
              <th scope="row" className="au-field"><code>{c.field}</code></th>
              <td>{cell(c.before)}</td>
              <td>{cell(c.after)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
