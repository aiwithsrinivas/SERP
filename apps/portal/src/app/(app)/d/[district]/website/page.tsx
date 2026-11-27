import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { CONTENT_STATUSES, PUBLIC_FIGURE_INDICATORS, SITE_SECTIONS, WEBSITE_ITEM_TYPES, publicSiteUrl } from '@serp/db';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { StatusChip } from '@/components/website/status-chip';
import { indicatorKey } from '@/lib/website-forms';
import { countsFor } from '@/lib/website-view';
import { publicSiteBaseUrl } from '@/server/config';
import { requireWebsite, type WebsiteSession } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('title') };
}

/** Overview: site switch, live address, helpline, what is in which state, and what still shows "Coming soon". */
// helpKey: content.website
export default async function WebsiteOverviewPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireWebsite(district);
  return (
    <Suspense fallback={<LoadingBlock />}>
      <Overview s={s} district={district} />
    </Suspense>
  );
}

const TAB_OF = { page: 'pages', post: 'updates', office: 'offices', person: 'people', product: 'products' } as const;

async function Overview({ s, district }: { s: WebsiteSession; district: string }) {
  const [t, locale] = await Promise.all([getTranslations('website'), getLocale()]);
  const o = s.overview;
  const base = publicSiteBaseUrl();
  const sum = (type: (typeof WEBSITE_ITEM_TYPES)[number], status: (typeof CONTENT_STATUSES)[number]) => countsFor(o, type)[status];
  const waiting = WEBSITE_ITEM_TYPES.reduce((n, type) => n + sum(type, 'in_review'), 0);
  const toPublish = WEBSITE_ITEM_TYPES.reduce((n, type) => n + sum(type, 'approved'), 0);
  const soon = SITE_SECTIONS.filter((sec) => countsFor(o, sec.item, sec.kinds).published === 0).map((sec) => t(`overview.sections.${sec.key}`));
  const missingFigures = PUBLIC_FIGURE_INDICATORS.filter((c) => !o.figures.indicators.includes(c)).map((c) => t(`figures.indicators.${indicatorKey(c)}`));
  if (missingFigures.length > 0) soon.push(t('overview.sections.figures', { names: missingFigures.join(', ') }));
  const fmt = new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN');

  return (
    <div className="grid gap-5">
      <div>
        <h1 className="text-2xl font-semibold">{t('title')}</h1>
        <p className="mt-1 text-sm text-muted">{t('intro')}</p>
      </div>
      <Notice tone="info">{t('liveNote')}</Notice>

      <section className="card grid gap-4 p-4" aria-labelledby="site-title">
        <div className="flex flex-wrap items-center gap-3">
          <h2 id="site-title" className="font-semibold">{t('overview.siteStatus')}</h2>
          <span className="pill" data-tone={o.site.enabled ? 'ok' : 'bad'} data-testid="site-switch">{o.site.enabled ? t('overview.on') : t('overview.off')}</span>
        </div>
        {!o.site.enabled ? <p className="text-sm text-muted">{t('overview.offBody')}</p> : null}
        <dl className="grid gap-3 sm:grid-cols-3">
          <div>
            <dt className="text-xs font-semibold uppercase tracking-wide text-muted">{t('overview.liveUrl')}</dt>
            <dd className="mt-1 grid gap-1 text-sm">
              {(['te', 'en'] as const).map((lang) => (
                <a key={lang} href={publicSiteUrl(base, lang, district)} target="_blank" rel="noopener noreferrer" className="link inline-flex items-center gap-1 break-all"
                  data-testid={`live-${lang}`}>
                  {lang === 'te' ? t('overview.openTe') : t('overview.openEn')}: {publicSiteUrl(base, lang, district)}
                  <Icon name="external" className="ic h-4 w-4" /><span className="sr-only"> {t('overview.newTab')}</span>
                </a>
              ))}
            </dd>
          </div>
          <div>
            <dt className="text-xs font-semibold uppercase tracking-wide text-muted">{t('overview.helpline')}</dt>
            <dd className="mt-1 text-sm">
              {typeof o.site.helpline === 'string' && o.site.helpline ? o.site.helpline : t('overview.notSet')}
              <span className="block text-xs text-muted">{o.site.helpline_overridden ? t('overview.districtValue') : t('overview.platformDefault')}</span>
            </dd>
          </div>
          <div>
            <dt className="text-xs font-semibold uppercase tracking-wide text-muted">{t('overview.grievance')}</dt>
            <dd className="mt-1 break-all text-sm">
              {typeof o.site.grievance_url === 'string' && o.site.grievance_url ? o.site.grievance_url : t('overview.notSet')}
              <span className="block text-xs text-muted">{o.site.grievance_url_overridden ? t('overview.districtValue') : t('overview.platformDefault')}</span>
            </dd>
          </div>
        </dl>
      </section>

      <section className="card grid gap-2 p-4" aria-labelledby="queue-title">
        <h2 id="queue-title" className="font-semibold">{t('queue.title')}</h2>
        <p className="text-sm" data-testid="waiting-count">{t('overview.waiting', { count: waiting })}</p>
        <p className="text-sm">{t('overview.toPublish', { count: toPublish })}</p>
        <Link href={`/d/${district}/website/queue`} className="link w-fit text-sm">{t('overview.openQueue')}</Link>
      </section>

      <section className="card" aria-labelledby="counts-title">
        <div className="border-b border-border-subtle px-4 py-3">
          <h2 id="counts-title" className="font-semibold">{t('overview.countsTitle')}</h2>
          <p className="text-xs text-muted">{t('overview.countsNote')}</p>
        </div>
        <div className="table-wrap">
          <table className="data-table" data-testid="counts-table">
            <thead>
              <tr>
                <th scope="col">{t('overview.content')}</th>
                {CONTENT_STATUSES.map((st) => <th key={st} scope="col"><StatusChip status={st} label={t(`status.${st}`)} /></th>)}
                <th scope="col">{t('overview.total')}</th>
              </tr>
            </thead>
            <tbody>
              {WEBSITE_ITEM_TYPES.map((type) => {
                const c = countsFor(o, type);
                const total = CONTENT_STATUSES.reduce((n, st) => n + c[st], 0);
                return (
                  <tr key={type}>
                    <th scope="row" className="text-left font-medium normal-case tracking-normal text-fg">
                      <Link href={`/d/${district}/website/${TAB_OF[type]}`} className="link">{t(`tabs.${TAB_OF[type]}`)}</Link>
                    </th>
                    {CONTENT_STATUSES.map((st) => <td key={st} className="tabular">{fmt.format(c[st])}</td>)}
                    <td className="tabular font-semibold">{fmt.format(total)}</td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </section>

      <section className="card grid gap-2 p-4" aria-labelledby="soon-title">
        <h2 id="soon-title" className="font-semibold">{t('overview.comingSoonTitle')}</h2>
        {soon.length === 0 ? <p className="text-sm">{t('overview.allLive')}</p> : (
          <>
            <p className="text-sm text-muted">{t('overview.comingSoonBody')}</p>
            <ul className="grid list-disc gap-1 pl-5 text-sm" data-testid="coming-soon">
              {soon.map((x) => <li key={x}>{x}</li>)}
            </ul>
          </>
        )}
      </section>
    </div>
  );
}
