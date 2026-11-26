import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { ItemTable } from '@/components/website/item-table';
import { canCreateDistrict, pickText } from '@/lib/website-view';
import { listPeople, requireWebsite, type WebsiteSession } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('people.title') };
}

/** Who's who and Our team (district level; no photo upload in slice 1). */
// helpKey: content.website
export default async function PeoplePage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireWebsite(district);
  return <Suspense fallback={<LoadingBlock />}><People s={s} district={district} /></Suspense>;
}

async function People({ s, district }: { s: WebsiteSession; district: string }) {
  const [t, locale, rows] = await Promise.all([getTranslations('website'), getLocale(), listPeople(s.be, district)]);
  const root = `/d/${district}/website`;
  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('people.title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('people.intro')}</p>
        </div>
        {canCreateDistrict(s.permissions, s.overview)
          ? <Link href={`${root}/people/new`} className="btn btn-primary"><Icon name="plus" />{t('people.new')}</Link> : null}
      </div>
      <ItemTable testId="people-table" base={`${root}/people`} previewBase={`${root}/preview/person`} emptyHint={t('list.emptyHint')} showArea={false}
        rows={rows.map((r) => {
          const designation = pickText(locale, r.designation_en, r.designation_te);
          const name = pickText(locale, r.name_en, r.name_te);
          return {
            id: r.id, title: name ? `${designation} · ${name}` : designation, kind: t(`people.kind.${r.kind}`), area: null,
            status: r.status, updatedAt: r.updated_at, updatedBy: r.updated_by_name,
          };
        })} />
    </div>
  );
}
