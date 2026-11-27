import Link from 'next/link';
import { getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { Collection } from '@/components/collection/collection';
import { ColStats } from '@/components/collection/parts';
import { FieldNotices, reportItem } from '@/components/field/field-view';
import { FIELD_PERMISSIONS, STATUS_ORDER } from '@/lib/field-view';
import { listReports, type FieldSession } from '@/server/field';

/** The three report lists (all / mine / review queue): cards grouped by status, a table view, sorts (collection pattern). */
export async function ReportList({ s, district, scope, done }: { s: FieldSession; district: string; scope: 'all' | 'mine' | 'review'; done?: string }) {
  const [t, rows] = await Promise.all([getTranslations('field'), listReports(s.be, district, scope)]);
  const key = scope === 'all' ? 'reports' : scope;
  const showReporter = scope !== 'mine';
  const items = await Promise.all(rows.map((r) => reportItem(district, r, { showReporter })));
  const groups = STATUS_ORDER.filter((st) => rows.some((r) => r.status === st)).map((st) => ({
    id: st, title: t(`status.${st}`), subtitle: t('list.caption', { n: rows.filter((r) => r.status === st).length }),
  }));
  const columns = [{ label: t('fields.form') }, { label: t('fields.place') }, ...(showReporter ? [{ label: t('fields.reporter') }] : []),
    { label: t('fields.status') }, { label: t('fields.sent') }];
  const sorts = scope === 'review'
    ? [{ id: 'waiting', label: t('list.sortWaiting'), key: 'waiting', dir: 'desc' as const }, { id: 'period', label: t('list.sortPeriod'), key: 'period', dir: 'desc' as const }]
    : [{ id: 'updated', label: t('list.sortUpdated'), key: 'updated', dir: 'desc' as const }, { id: 'period', label: t('list.sortPeriod'), key: 'period', dir: 'desc' as const }];
  return (
    <div className="grid gap-5">
      <FieldNotices done={done} />
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t(`${key}.title`)}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t(`${key}.intro`)}</p>
        </div>
        {scope !== 'review' && s.permissions.has(FIELD_PERMISSIONS.reportCreate)
          ? <Link href={`/d/${district}/field/reports/new`} className="btn btn-primary"><Icon name="plus" />{t('reports.new')}</Link> : null}
      </div>
      {rows.length === 0 ? <EmptyState title={t(`${key}.empty`)}><p>{t(`${key}.emptyHint`)}</p></EmptyState> : (
        <Collection id={`field-${scope}`} testId={`reports-${scope}`} label={t(`${key}.title`)} level={2} pageSize={12} open="all"
          groups={groups} items={items} columns={columns} sorts={sorts}
          stats={<ColStats items={[{ label: t('list.shown'), value: String(rows.length) }, { label: t('list.overdue'), value: String(rows.filter((r) => r.overdue).length) }]} />} />
      )}
    </div>
  );
}
