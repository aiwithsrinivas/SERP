import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Collection } from '@/components/collection/collection';
import { FieldNotices, monthTitle, visitItem } from '@/components/field/field-view';
import { FIELD_PERMISSIONS } from '@/lib/field-view';
import { listVisits, requireField, type FieldSession } from '@/server/field';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('field'))('visits.title') };
}

/** Visits the user can see (RLS: their own, or field.visit.read over the place), grouped by month, newest first (collection). */
// helpKey: field.reports
export default async function VisitsPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<{ done?: string }> }) {
  const { district } = await params;
  const s = await requireField(district);
  if (!s.permissions.has(FIELD_PERMISSIONS.visitRead) && !s.permissions.has(FIELD_PERMISSIONS.visitCreate)) forbidden();
  return <Suspense fallback={<LoadingBlock />}><Visits s={s} district={district} done={(await searchParams).done} /></Suspense>;
}

async function Visits({ s, district, done }: { s: FieldSession; district: string; done?: string }) {
  const [t, locale, rows] = await Promise.all([getTranslations('field'), getLocale(), listVisits(s.be, district)]);
  const showVisitor = s.permissions.has(FIELD_PERMISSIONS.visitRead);
  const items = await Promise.all(rows.map((v) => visitItem(district, v, { showVisitor })));
  const months = [...new Set(rows.map((v) => v.visited_on.slice(0, 7)))];
  const groups = months.map((m) => ({ id: m, title: monthTitle(locale, m), subtitle: t('list.caption', { n: rows.filter((v) => v.visited_on.startsWith(m)).length }) }));
  const columns = [{ label: t('fields.visitedOn') }, { label: t('fields.place') }, { label: t('fields.purpose') },
    ...(showVisitor ? [{ label: t('fields.visitor') }] : []), { label: t('list.filesCol') }];
  return (
    <div className="grid gap-5">
      <FieldNotices done={done} />
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('visits.title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('visits.intro')}</p>
        </div>
        {s.permissions.has(FIELD_PERMISSIONS.visitCreate)
          ? <Link href={`/d/${district}/field/visits/new`} className="btn btn-primary"><Icon name="plus" />{t('visits.new')}</Link> : null}
      </div>
      {rows.length === 0 ? <EmptyState title={t('visits.empty')}><p>{t('visits.emptyHint')}</p></EmptyState> : (
        <Collection id="field-visits" testId="visits" label={t('visits.title')} level={2} pageSize={12} open="first" groups={groups} items={items}
          columns={columns} sorts={[{ id: 'date', label: t('list.sortDate'), key: 'date', dir: 'desc' as const }]} />
      )}
    </div>
  );
}
