import type { Metadata } from 'next';
import { JsonLd } from '@/components/json-ld';
import { PageHero } from '@/components/site/bits';
import { SiteShell } from '@/components/site/chrome';
import { pick } from '@/lib/content';
import type { SitePage } from '@/lib/site-routing';
import { loadPages } from '@/server/data';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams, type SiteParams } from '@/server/page';
import { href } from '@/server/site';

export const revalidate = 300;

export async function generateMetadata(props: SiteParams): Promise<Metadata> {
  const ctx = await siteFromParams(props);
  return pageMetadata(ctx, 'sitemap', (await texts(ctx.locale, 'site.policy.sitemap')).t('title'));
}

/** GIGW sitemap page, generated from the navigation and the district's published scheme pages. */
export default async function SitemapPage(props: SiteParams) {
  const ctx = await siteFromParams(props);
  const { locale } = ctx;
  const [t, c, nav, f, bz, sch, upd, ct, pr] = await Promise.all([
    texts(locale, 'site.policy.sitemap'), texts(locale, 'site.chrome'), texts(locale, 'site.nav'), texts(locale, 'site.footer'),
    texts(locale, 'site.buyers'), texts(locale, 'site.schemes'), texts(locale, 'site.updates'), texts(locale, 'site.contact'),
    texts(locale, 'site.products'),
  ]);
  const schemes = await loadPages(ctx.site.code, 'scheme');
  const main: [SitePage, string][] = [
    ['home', nav.t('home')], ['about', nav.t('about')], ['schemes', nav.t('schemes')], ['start-a-business', nav.t('business')],
    ['livelihoods', nav.t('livelihoods')], ['projects', nav.t('projects')], ['updates', upd.t('title')], ['contact', ct.t('title')],
    ['for-buyers', bz.t('crumb')], ['products', pr.t('crumb')],
  ];
  const policies: [SitePage, string][] = [
    ['accessibility', f.t('accessibility')], ['privacy', f.t('privacy')], ['terms', f.t('terms')], ['hyperlink-policy', f.t('hyperlink')],
    ['copyright', f.t('copyright')], ['help', f.t('help')], ['screen-reader-access', c.t('screenReader')], ['sitemap', f.t('sitemap')],
  ];
  return (
    <SiteShell ctx={ctx} page="sitemap">
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: t.t('title'), page: 'sitemap' }])} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: t.t('title') }]}
        eyebrow={{ icon: 'sitemap', text: f.t('policies') }}
        title={t.t('title')}
        te={t.te('title')}
        lead={t.t('lead')}
      />
      <div className="wrap policy-body">
        <h2>{t.t('main')}</h2>
        <ul className="sitemap-list">{main.map(([p, label]) => <li key={p}><a href={href(ctx, p)}>{label}</a></li>)}</ul>
        {schemes.length > 0 ? (
          <>
            <h2>{t.t('schemes')}</h2>
            <ul className="sitemap-list">
              {schemes.map((s) => <li key={s.id}><a href={`${href(ctx, 'schemes')}/${s.slug}`}>{pick(locale, s.title_en, s.title_te)}</a></li>)}
            </ul>
          </>
        ) : <p>{sch.t('emptyTitle')}</p>}
        <h2>{t.t('policies')}</h2>
        <ul className="sitemap-list">{policies.map(([p, label]) => <li key={p}><a href={href(ctx, p)}>{label}</a></li>)}</ul>
      </div>
    </SiteShell>
  );
}
