import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { CONTENT_STATUSES, type ContentStatus } from '@serp/db/website';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColDistribution, type Tone } from '@/components/collection/parts';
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

const STATUS_TONE: Record<ContentStatus, Tone> = { draft: 'muted', in_review: 'warn', approved: 'info', published: 'ok', withdrawn: 'bad' };

/**
 * Items of one content type as the shared collection (owner request: no endless scrolling): grouped by workflow status
 * (draft → in review → approved → published → withdrawn), searchable, filterable by type and area, cards or table.
 * Each card opens the item (its edit page, where the workflow guards apply) and its preview. The wrapper keeps the
 * list's test id (e.g. `post-table`) so links stay inside it in both views.
 */
export async function ItemTable({ rows, base, previewBase, testId, emptyHint, showArea = true }: {
  rows: ItemRow[]; base: string; previewBase: string; testId: string; emptyHint: string; showArea?: boolean;
}) {
  const [t, tc, locale] = await Promise.all([getTranslations('website'), getTranslations('collection'), getLocale()]);
  if (rows.length === 0) {
    return <EmptyState title={t('list.empty')}><p>{emptyHint}</p></EmptyState>;
  }
  const wholeDistrict = t('list.wholeDistrict');
  const kinds = [...new Set(rows.map((r) => r.kind))];
  const areas = [...new Set(rows.map((r) => r.area ?? wholeDistrict))];
  const items: CollectionItem[] = rows.map((r) => {
    const title = r.title || t('list.untitled');
    const updated = `${formatDay(locale, r.updatedAt)}${r.updatedBy ? ` · ${t('list.by', { name: r.updatedBy })}` : ''}`;
    const preview = (
      <ColAction href={`${previewBase}/${r.id}`} label={t('list.previewLabel', { title })}>{t('list.preview')}</ColAction>
    );
    return {
      id: r.id,
      group: r.status,
      search: [title, r.kind, r.area ?? wholeDistrict, r.updatedBy ?? ''].join(' '),
      facets: { kind: r.kind, area: r.area ?? wholeDistrict },
      sort: { updated: r.updatedAt, name: title },
      card: (
        <ColCard testId="item-card" data={{ status: r.status }} title={title} href={`${base}/${r.id}`} tone={STATUS_TONE[r.status]}
          chips={<StatusChip status={r.status} label={t(`status.${r.status}`)} />}
          meta={<>
            <span>{r.kind}{showArea ? ` · ${r.area ?? wholeDistrict}` : ''}</span>
            <span className="tabular">{updated}</span>
          </>}
          actions={<>
            <ColAction primary href={`${base}/${r.id}`} label={t('list.editLabel', { title })}>{t('list.edit')}</ColAction>
            {preview}
          </>} />
      ),
      row: (
        <tr>
          <td><Link href={`${base}/${r.id}`} className="link font-medium">{title}</Link></td>
          <td>{r.kind}</td>
          {showArea ? <td>{r.area ?? wholeDistrict}</td> : null}
          <td><StatusChip status={r.status} label={t(`status.${r.status}`)} /></td>
          <td className="tabular whitespace-nowrap text-muted">
            {formatDay(locale, r.updatedAt)}{r.updatedBy ? <span className="block text-xs">{t('list.by', { name: r.updatedBy })}</span> : null}
          </td>
          <td>
            <Link href={`${previewBase}/${r.id}`} className="link text-sm" aria-label={t('list.previewLabel', { title })}>{t('list.preview')}</Link>
          </td>
        </tr>
      ),
    };
  });
  const present = CONTENT_STATUSES.filter((st) => rows.some((r) => r.status === st));
  return (
    <div data-testid={testId}>
      <Collection id={`website-${testId}`} testId={`${testId}-items`} label={t('list.items')} level={2}
        groups={present.map((st) => ({ id: st, title: t(`status.${st}`) }))} items={items} pageSize={12}
        open={present.length <= 3 ? 'all' : present.filter((st) => st !== 'withdrawn')}
        columns={[
          { label: t('list.name') }, { label: t('list.kind') }, ...(showArea ? [{ label: t('list.area') }] : []),
          { label: t('statusLabel') }, { label: t('list.updated') }, { label: t('list.preview') },
        ]}
        sorts={[
          { id: 'updated', label: tc('sortNewest'), key: 'updated', dir: 'desc' },
          { id: 'name', label: tc('sortName'), key: 'name', dir: 'asc' },
        ]}
        facets={[
          ...(kinds.length > 1 ? [{ id: 'kind', label: t('list.kind'), options: kinds.map((k) => ({ value: k, label: k })) }] : []),
          ...(showArea && areas.length > 1 ? [{ id: 'area', label: t('list.area'), options: areas.map((a) => ({ value: a, label: a })) }] : []),
        ]}
        stats={<ColDistribution label={t('list.byStatus')}
          parts={CONTENT_STATUSES.map((st) => ({ label: t(`status.${st}`), n: rows.filter((r) => r.status === st).length, tone: STATUS_TONE[st] }))} />} />
    </div>
  );
}
