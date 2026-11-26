import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { ItemTable } from '@/components/website/item-table';
import { pickText, WEBSITE_PERMISSIONS } from '@/lib/website-view';
import { listPosts, requireWebsite, type WebsiteSession } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('updates.title') };
}

/** Notices, tenders, news, events and stories (RLS: an APM sees the updates of their mandal only). */
// helpKey: content.website
export default async function UpdatesPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireWebsite(district);
  return <Suspense fallback={<LoadingBlock />}><Updates s={s} district={district} /></Suspense>;
}

async function Updates({ s, district }: { s: WebsiteSession; district: string }) {
  const [t, locale, rows] = await Promise.all([getTranslations('website'), getLocale(), listPosts(s.be, district)]);
  const root = `/d/${district}/website`;
  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('updates.title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('updates.intro')}</p>
        </div>
        {s.permissions.has(WEBSITE_PERMISSIONS.create)
          ? <Link href={`${root}/updates/new`} className="btn btn-primary"><Icon name="plus" />{t('updates.new')}</Link> : null}
      </div>
      <ItemTable testId="post-table" base={`${root}/updates`} previewBase={`${root}/preview/post`} emptyHint={t('list.emptyHint')}
        rows={rows.map((r) => ({
          id: r.id, title: pickText(locale, r.title_en, r.title_te), kind: t(`updates.kind.${r.kind}`),
          area: r.geo_name_en ? pickText(locale, r.geo_name_en, r.geo_name_te) : null,
          status: r.status, updatedAt: r.updated_at, updatedBy: r.updated_by_name,
        }))} />
    </div>
  );
}
