import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { formatDate } from '@serp/i18n';
import { Icon } from '@/components/icon';
import { JsonLd } from '@/components/json-ld';
import { ContentSec, Note, PageHero, Prose, WithToc } from '@/components/site/bits';
import { lookOf } from '@/components/site/cards';
import { districtName, helplineOf, SiteShell } from '@/components/site/chrome';
import { cx } from '@/lib/cx';
import { paragraphs, pick } from '@/lib/content';
import { loadPage } from '@/server/data';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams } from '@/server/page';
import { href } from '@/server/site';

export const revalidate = 300;
export const dynamicParams = true;

// Scheme pages are generated on first request and then served from the ISR cache.
export async function generateStaticParams() {
  return [];
}

type Params = { params: Promise<{ locale: string; site: string; slug: string }> };

async function load(props: Params) {
  const ctx = await siteFromParams(props);
  const { slug } = await props.params;
  if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(slug)) notFound();
  const scheme = await loadPage(ctx.site.code, 'scheme', slug);
  if (!scheme) notFound(); // drafts, approved-but-unpublished and withdrawn pages are never shown
  return { ctx, scheme };
}

export async function generateMetadata(props: Params): Promise<Metadata> {
  const { ctx, scheme } = await load(props);
  return pageMetadata(ctx, `schemes/${scheme.slug}`, pick(ctx.locale, scheme.title_en, scheme.title_te), pick(ctx.locale, scheme.summary_en, scheme.summary_te) || undefined);
}

export default async function SchemePage(props: Params) {
  const { ctx, scheme } = await load(props);
  const { locale } = ctx;
  const [s, c, nav, cat, cm] = await Promise.all([
    texts(locale, 'site.schemes'), texts(locale, 'site.chrome'), texts(locale, 'site.nav'), texts(locale, 'site.cat'), texts(locale, 'site.common'),
  ]);
  const title = pick(locale, scheme.title_en, scheme.title_te);
  const look = lookOf(scheme.category);
  const tel = helplineOf(ctx);
  const body = paragraphs(pick(locale, scheme.body_en, scheme.body_te));

  return (
    <SiteShell ctx={ctx} page="schemes">
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: s.t('crumb'), page: 'schemes' }, { name: title, page: `schemes/${scheme.slug}` }])} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: s.t('crumb'), href: href(ctx, 'schemes') }, { label: title }]}
        eyebrow={{ icon: look.icon, text: scheme.category && cat.has(scheme.category) ? cat.t(scheme.category) : s.t('eyebrow') }}
        title={title}
        te={locale === 'en' && scheme.title_te ? scheme.title_te : undefined}
        lead={pick(locale, scheme.summary_en, scheme.summary_te) || undefined}
        art={look.art}
        tone="mango"
      />
      <WithToc
        title={c.t('onThisPage')}
        items={[{ id: 'what', label: s.t('detailsLink') }, { id: 'where', label: s.t('whereTitle') }]}
        help={{ title: c.t('tocHelpTitle'), body: c.t('tocHelpBody'), call: c.t('call', { number: tel ?? '' }), tel }}
      >
        <ContentSec id="what" title={s.t('detailsLink')}>
          <Prose paragraphs={body} />
          <Note>{s.t('schemeSource', { district: districtName(ctx) })}</Note>
          <Note icon="shield"><strong>{s.t('stayTitle')}</strong> {s.t('stayBody')}</Note>
        </ContentSec>
        <ContentSec id="where" title={s.t('whereTitle')}>
          <div className="place-card">
            <span className="ic-tile"><Icon name="pin" size={26} /></span>
            <div><p>{s.t('whereBody', { number: tel ?? '' })}</p></div>
            <a className={cx('btn btn-outline')} href={href(ctx, 'contact', 'ps-mandal')}>{(await texts(locale, 'site.footer')).t('mandalOffice')} <Icon name="arrowRight" size={18} /></a>
          </div>
        </ContentSec>
        <p className="page-updated">{cm.t('pageUpdated', { date: formatDate(scheme.updated_at, locale) })}</p>
      </WithToc>
    </SiteShell>
  );
}
