import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import type { ContentStatus } from '@serp/db/website';
import { EmptyState } from '@/components/empty-state';
import { formatDay } from '@/lib/names';
import { StatusChip } from './status-chip';

export interface ItemRow {
  id: string;
  title: string;
  kind: string;
  area: string | null;
  status: ContentStatus;
  updatedAt: string;
  updatedBy: string | null;
}

/** List of one content type: title (opens the item), type, area, status, last change and a preview link. */
export async function ItemTable({ rows, base, previewBase, testId, emptyHint, showArea = true }: {
  rows: ItemRow[]; base: string; previewBase: string; testId: string; emptyHint: string; showArea?: boolean;
}) {
  const [t, locale] = await Promise.all([getTranslations('website'), getLocale()]);
  if (rows.length === 0) {
    return <EmptyState title={t('list.empty')}><p>{emptyHint}</p></EmptyState>;
  }
  return (
    <div className="card table-wrap">
      <table className="data-table" data-testid={testId}>
        <thead>
          <tr>
            <th scope="col">{t('list.name')}</th>
            <th scope="col">{t('list.kind')}</th>
            {showArea ? <th scope="col">{t('list.area')}</th> : null}
            <th scope="col">{t('statusLabel')}</th>
            <th scope="col">{t('list.updated')}</th>
            <th scope="col"><span className="sr-only">{t('list.preview')}</span></th>
          </tr>
        </thead>
        <tbody>
          {rows.map((r) => (
            <tr key={r.id}>
              <td><Link href={`${base}/${r.id}`} className="link font-medium">{r.title || t('list.untitled')}</Link></td>
              <td>{r.kind}</td>
              {showArea ? <td>{r.area ?? t('list.wholeDistrict')}</td> : null}
              <td><StatusChip status={r.status} label={t(`status.${r.status}`)} /></td>
              <td className="tabular whitespace-nowrap text-muted">
                {formatDay(locale, r.updatedAt)}{r.updatedBy ? <span className="block text-xs">{t('list.by', { name: r.updatedBy })}</span> : null}
              </td>
              <td>
                <Link href={`${previewBase}/${r.id}`} className="link text-sm" aria-label={t('list.previewLabel', { title: r.title || t('list.untitled') })}>
                  {t('list.preview')}
                </Link>
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
