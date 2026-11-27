import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { publicSiteUrl, WEBSITE_ITEM_TYPES, type ContentStatus, type WebsiteItemType } from '@serp/db';
import { Icon } from '@/components/icon';
import { Notice } from '@/components/notice';
import { PreviewBlock, type PreviewItem } from '@/components/website/preview-block';
import { StatusChip } from '@/components/website/status-chip';
import { ITEM_SECTION, pickText, publicPagePath } from '@/lib/website-view';
import { publicSiteBaseUrl } from '@/server/config';
import { listProducts, productCategories } from '@/server/products';
import { listOffices, listPages, listPeople, listPosts, requireWebsite, type WebsiteSession } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('preview.title') };
}

async function load(s: WebsiteSession, district: string, type: WebsiteItemType, id: string): Promise<PreviewItem | null> {
  if (type === 'office') { const item = (await listOffices(s.be, district, id))[0]; return item ? { type, item } : null; }
  if (type === 'person') { const item = (await listPeople(s.be, district, id))[0]; return item ? { type, item } : null; }
  if (type === 'post') { const item = (await listPosts(s.be, district, id))[0]; return item ? { type, item } : null; }
  if (type === 'product') {
    const [item, categories] = await Promise.all([listProducts(s.be, district, id).then((r) => r[0]), productCategories(s.be, district)]);
    return item ? { type, item, categories } : null;
  }
  const item = (await listPages(s.be, district, id))[0];
  return item ? { type: 'page', item } : null;
}

function titleOf(locale: string, p: PreviewItem): string {
  switch (p.type) {
    case 'office': return pickText(locale, p.item.name_en, p.item.name_te);
    case 'person': return pickText(locale, p.item.designation_en, p.item.designation_te);
    case 'post': return pickText(locale, p.item.title_en, p.item.title_te);
    case 'product': return pickText(locale, p.item.name_en, p.item.name_te);
    default: return pickText(locale, p.item.title_en, p.item.title_te);
  }
}

/**
 * Read-only preview of one item in both languages, styled like the public page block. Staff only (this route needs a
 * signed-in session and content.page.read); the public site itself reads published rows only (public_site.*).
 */
// helpKey: content.website
export default async function PreviewPage({ params }: { params: Promise<{ district: string; type: string; id: string }> }) {
  const { district, type, id } = await params;
  if (!(WEBSITE_ITEM_TYPES as readonly string[]).includes(type) || !uuidSchema.safeParse(id).success) notFound();
  const s = await requireWebsite(district);
  const itemType = type as WebsiteItemType;
  const [t, locale, preview] = await Promise.all([getTranslations('website'), getLocale(), load(s, district, itemType, id)]);
  if (!preview) notFound();
  const status: ContentStatus = preview.item.status;
  const title = titleOf(locale, preview);
  const page = preview.type === 'product' ? publicPagePath('product', 'product', preview.item.slug)
    : publicPagePath(itemType, preview.item.kind, preview.type === 'page' ? preview.item.slug : null);
  const base = publicSiteBaseUrl();
  const root = `/d/${district}/website`;
  return (
    <div className="grid gap-5">
      <nav aria-label="breadcrumb" className="text-sm">
        <Link href={`${root}/${ITEM_SECTION[itemType]}/${id}`} className="link">{t('form.back', { section: title || t('list.untitled') })}</Link>
      </nav>
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-2xl font-semibold">{t('preview.title')}: {title || t('list.untitled')}</h1>
        <StatusChip status={status} label={t(`status.${status}`)} />
      </div>
      <Notice tone="info">{t('preview.banner')}</Notice>
      {status === 'published' ? (
        <p className="text-sm">
          {t('preview.live')}{' '}
          <a href={publicSiteUrl(base, locale === 'te' ? 'te' : 'en', district, page)} target="_blank" rel="noopener noreferrer" className="link inline-flex items-center gap-1">
            {t('preview.openLive')}<Icon name="external" className="ic h-4 w-4" /><span className="sr-only"> {t('overview.newTab')}</span>
          </a>
        </p>
      ) : <p className="text-sm text-muted" data-testid="not-live">{t('preview.notLive', { status: t(`status.${status}`) })}</p>}
      <div className="bi-grid">
        <PreviewBlock preview={preview} lang="en" heading={t('form.english')} />
        <PreviewBlock preview={preview} lang="te" heading={t('form.telugu')} />
      </div>
    </div>
  );
}
