import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { formatDate } from '@serp/i18n';
import { productPage } from '@serp/db';
import { Icon } from '@/components/icon';
import { JsonLd } from '@/components/json-ld';
import { ContentSec, HeroFacts, Note, PageHero, Prose, WithToc } from '@/components/site/bits';
import { helplineOf, SiteShell } from '@/components/site/chrome';
import { categoryName, HowToBuy, ProductCard, productLook, productTexts } from '@/components/site/products';
import { loadOffices, loadProduct, loadProductCategories, loadProducts } from '@/server/data';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams } from '@/server/page';
import { canonicalUrl, href } from '@/server/site';

export const revalidate = 300;
export const dynamicParams = true;

// Product pages are generated on first request and then served from the ISR cache.
export async function generateStaticParams() {
  return [];
}

type Params = { params: Promise<{ locale: string; site: string; slug: string }> };
const SLUG = /^[a-z0-9]+(-[a-z0-9]+)*$/;

async function load(props: Params) {
  const ctx = await siteFromParams(props);
  const { slug } = await props.params;
  if (!SLUG.test(slug) || slug.length > 80) notFound();
  const product = await loadProduct(ctx.site.code, slug);
  if (!product) notFound(); // drafts, approved-but-unpublished, withdrawn and other districts' products are never shown
  return { ctx, product };
}

export async function generateMetadata(props: Params): Promise<Metadata> {
  const { ctx, product } = await load(props);
  const x = await productTexts(ctx, product);
  return pageMetadata(ctx, productPage(product.slug), x.name, x.description ?? `${x.priceLine} · ${x.who}`);
}

/**
 * One published product (PUBLIC_WEBSITE_SITEMAP "Product pages"): breadcrumb, description, price / minimum order /
 * availability when given, producer TYPE and district only (ADR-19), how to buy (contact the DRDA; no form), and For
 * buyers for bulk. JSON-LD Product without an offer (no price or availability is asserted to search engines).
 */
export default async function ProductPage(props: Params) {
  const { ctx, product } = await load(props);
  const { locale } = ctx;
  const [x, c, nav, cm, categories, all, offices] = await Promise.all([
    productTexts(ctx, product), texts(locale, 'site.chrome'), texts(locale, 'site.nav'), texts(locale, 'site.common'),
    loadProductCategories(ctx.site.code), loadProducts(ctx.site.code), loadOffices(ctx.site.code),
  ]);
  const pr = x.pr;
  const tel = helplineOf(ctx);
  const cat = categoryName(ctx, categories, product.category, pr.t('otherCategory'));
  const look = productLook(categories.find((k) => k.key === product.category));
  const more = all.filter((p) => p.slug !== product.slug && p.category === product.category).slice(0, 3);
  const rows: [string, string][] = [
    [pr.t('price'), x.priceLine],
    ...(x.minOrder ? [[pr.t('minOrder'), x.minOrder] as [string, string]] : []),
    ...(x.availability ? [[pr.t('availability'), x.availability] as [string, string]] : []),
    [pr.t('madeBy'), x.who],
    ...(x.note ? [[pr.t('note'), x.note] as [string, string]] : []),
  ];
  const ld = {
    '@context': 'https://schema.org',
    '@type': 'Product',
    name: product.name_en,
    ...(product.name_te ? { alternateName: product.name_te } : {}),
    ...(product.description_en ? { description: product.description_en } : {}),
    category: categoryName({ ...ctx, locale: 'en' }, categories, product.category, 'Other products'),
    url: canonicalUrl(ctx, productPage(product.slug)),
    ...(x.image ? { image: x.image } : {}),
  };
  return (
    <SiteShell ctx={ctx} page="products">
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: pr.t('crumb'), page: 'products' },
        { name: x.name, page: productPage(product.slug) }])} />
      <JsonLd data={ld} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: pr.t('crumb'), href: href(ctx, 'products') },
          { label: cat, href: `${href(ctx, 'products')}#cat-${product.category}` }, { label: x.name }]}
        eyebrow={{ icon: look.icon, text: cat }}
        title={x.name}
        te={locale === 'en' && product.name_te ? product.name_te : undefined}
        lead={x.description ?? undefined}
        tone="mango"
        side={<HeroFacts facts={[
          { icon: 'rupee', title: x.priceLine, text: x.price ? pr.t('priceConfirmed') : pr.t('priceAsk') },
          ...(x.minOrder ? [{ icon: 'package' as const, title: `${pr.t('minOrder')}: ${x.minOrder}` }] : []),
          ...(x.availability ? [{ icon: 'calendar' as const, title: `${pr.t('availability')}: ${x.availability}` }] : []),
        ]} />}
      />
      <WithToc
        title={c.t('onThisPage')}
        items={[{ id: 'details', label: pr.t('detailsTitle') }, { id: 'buy', label: pr.t('buyTitle') }, { id: 'next', label: pr.t('nextTitle') },
          ...(more.length ? [{ id: 'more', label: pr.t('moreTitle') }] : [])]}
        help={{ title: c.t('tocHelpTitle'), body: c.t('tocHelpBody'), call: c.t('call', { number: tel ?? '' }), tel }}
      >
        <ContentSec id="details" title={pr.t('detailsTitle')}>
          {x.image ? (
            <p><img src={x.image} alt={(locale === 'te' ? product.image_alt_te : product.image_alt_en) ?? product.image_alt_en ?? x.name}
              width={product.image_width ?? 800} height={product.image_height ?? 600} loading="lazy" style={{ maxWidth: '100%', height: 'auto', borderRadius: 12 }} /></p>
          ) : null}
          {x.description ? <Prose paragraphs={[x.description]} /> : null}
          <ul className="checklist" data-testid="product-details">
            {rows.map(([k, v]) => <li key={k}><Icon name="checkCircle" size={20} /><span><strong>{k}:</strong> {v}</span></li>)}
          </ul>
          <div className="place-card" style={{ marginTop: 18 }}>
            <span className="ic-tile"><Icon name="lock" size={26} /></span>
            <div><h3>{pr.t('groupTitle')}</h3><p>{pr.t('groupBody')}</p></div>
          </div>
          <Note>{pr.t('detailNote')}</Note>
        </ContentSec>
        <ContentSec id="buy" title={pr.t('buyTitle')}>
          <HowToBuy ctx={ctx} offices={offices} productName={x.name} />
        </ContentSec>
        <ContentSec id="next" title={pr.t('nextTitle')}>
          <ol className="how3 plain">
            {[1, 2, 3].map((n) => <li key={n}><h3>{pr.t(`next${n}`)}</h3><p>{pr.t(`next${n}d`)}</p></li>)}
          </ol>
        </ContentSec>
        {more.length ? (
          <ContentSec id="more" title={pr.t('moreTitle')}>
            <ul className="scheme-grid">{more.map((p) => <li key={p.id}><ProductCard ctx={ctx} product={p} categories={categories} /></li>)}</ul>
          </ContentSec>
        ) : null}
        <p className="note-line"><a className="more" href={href(ctx, 'products')}>{pr.t('backToList')} <Icon name="arrowRight" size={18} /></a></p>
        <p className="page-updated">{cm.t('pageUpdated', { date: formatDate(product.updated_at, locale) })}</p>
      </WithToc>
    </SiteShell>
  );
}
