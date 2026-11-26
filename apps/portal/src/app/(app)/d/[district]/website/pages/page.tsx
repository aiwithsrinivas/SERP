import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { ABOUT_PAGE_SLUGS, POLICY_PAGE_SLUGS } from '@serp/db';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { ItemTable } from '@/components/website/item-table';
import { canCreateDistrict, pickText } from '@/lib/website-view';
import { listPages, requireWebsite, type WebsiteSession } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('pages.title') };
}

/** About, policy and scheme pages (plain text, both languages). */
// helpKey: content.website
export default async function PagesPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireWebsite(district);
  return <Suspense fallback={<LoadingBlock />}><Pages s={s} district={district} /></Suspense>;
}

const KNOWN_SLUGS: readonly string[] = [...ABOUT_PAGE_SLUGS, ...POLICY_PAGE_SLUGS];

async function Pages({ s, district }: { s: WebsiteSession; district: string }) {
  const [t, locale, rows] = await Promise.all([getTranslations('website'), getLocale(), listPages(s.be, district)]);
  const root = `/d/${district}/website`;
  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('pages.title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('pages.intro')}</p>
        </div>
        {canCreateDistrict(s.permissions, s.overview)
          ? <Link href={`${root}/pages/new`} className="btn btn-primary"><Icon name="plus" />{t('pages.new')}</Link> : null}
      </div>
      <ItemTable testId="page-table" base={`${root}/pages`} previewBase={`${root}/preview/page`} emptyHint={t('list.emptyHint')} showArea={false}
        rows={rows.map((r) => ({
          id: r.id, title: pickText(locale, r.title_en, r.title_te),
          kind: r.kind !== 'scheme' && KNOWN_SLUGS.includes(r.slug) ? `${t(`pages.kind.${r.kind}`)} · ${t(`pages.slugs.${r.slug}`)}` : `${t(`pages.kind.${r.kind}`)} · ${r.slug}`,
          area: null, status: r.status, updatedAt: r.updated_at, updatedBy: r.updated_by_name,
        }))} />
    </div>
  );
}
