import type { Metadata } from 'next';
import { Icon } from '@/components/icon';
import { JsonLd } from '@/components/json-ld';
import { Empty, HeroFacts, More, Note, PageHero, SecHead } from '@/components/site/bits';
import { districtName, SiteShell } from '@/components/site/chrome';
import { categoryName, HowToBuy, ProductCard, productLook } from '@/components/site/products';
import { groupProducts } from '@/lib/products';
import { loadOffices, loadProductCategories, loadProducts } from '@/server/data';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams, type SiteParams } from '@/server/page';
import { href } from '@/server/site';

export const revalidate = 300;

export async function generateMetadata(props: SiteParams): Promise<Metadata> {
  const ctx = await siteFromParams(props);
  const pr = await texts(ctx.locale, 'site.products');
  return pageMetadata(ctx, 'products', pr.t('crumb'), pr.t('lead'));
}

/**
 * Buy from SHGs (PUBLIC_WEBSITE_SITEMAP "/products"; DATABASE_DESIGN §10.3), read-only: the district's PUBLISHED products
 * from public_site.products, grouped by the configured categories, with category chips (anchors, no script), simple cards
 * (name, category, unit, price or "Price on request", producer type · district) and how to buy (contact the DRDA; no form,
 * CLAUDE.md principle 10). With no published product the designed "coming soon" state is shown.
 */
export default async function ProductsPage(props: SiteParams) {
  const ctx = await siteFromParams(props);
  const { locale } = ctx;
  const [pr, c, nav, products, categories, offices] = await Promise.all([
    texts(locale, 'site.products'), texts(locale, 'site.chrome'), texts(locale, 'site.nav'),
    loadProducts(ctx.site.code), loadProductCategories(ctx.site.code), loadOffices(ctx.site.code),
  ]);
  const district = districtName(ctx);
  const { configured, other } = groupProducts(categories, products);
  return (
    <SiteShell ctx={ctx} page="products">
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: pr.t('crumb'), page: 'products' }])} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: pr.t('crumb') }]}
        eyebrow={{ icon: 'store', text: pr.t('eyebrow') }}
        title={pr.t('title')}
        te={pr.te('title')}
        lead={pr.t('lead')}
        tone="mango"
        side={<HeroFacts facts={[
          { icon: 'users', title: pr.t('fact1'), text: pr.t('fact1d') },
          { icon: 'rupeeOff', title: pr.t('fact2'), text: pr.t('fact2d') },
          { icon: 'package', title: pr.t('fact3'), text: pr.t('fact3d') },
        ]} />}
      />
      <div className="wrap" style={{ paddingBlock: '44px 88px' }}>
        {products.length === 0 ? (
          <Empty icon="store" title={pr.t('emptyTitle', { district })}
            links={<><More href={href(ctx, 'livelihoods', 'ps-fpo')}>{pr.t('howGroups')}</More><More href={href(ctx, 'contact')}>{pr.t('contactDrda')}</More></>}>
            {pr.t('emptyBody')}
          </Empty>
        ) : (
          <section aria-labelledby="prd-h" data-testid="product-list">
            <SecHead id="prd-h" eyebrow={{ icon: 'store', text: pr.t('listEyebrow') }} title={pr.t('listTitle', { district })}
              te={pr.te('listTitle', { district: ctx.site.name_te ?? ctx.site.name_en })} lead={pr.t('count', { n: products.length })} />
            <nav aria-label={pr.t('categories')}>
              <ul className="cat-bar upd-jump" data-testid="product-chips">
                {configured.map((k) => (
                  <li key={k.key}>
                    <a className="fchip" href={`#cat-${k.key}`}><Icon name={productLook(categories.find((x) => x.key === k.key)).icon} size={18} />{categoryName(ctx, categories, k.key, '')} <span className="n">{k.items.length}</span></a>
                  </li>
                ))}
                {other.length ? <li><a className="fchip" href="#cat-other">{pr.t('otherCategory')} <span className="n">{other.length}</span></a></li> : null}
              </ul>
            </nav>
            {configured.map((k) => (
              <section key={k.key} id={`cat-${k.key}`} aria-labelledby={`cat-${k.key}-h`} style={{ marginTop: 36, scrollMarginTop: 90 }}>
                <h3 id={`cat-${k.key}-h`} className="block-h">{categoryName(ctx, categories, k.key, '')}</h3>
                <ul className="scheme-grid">
                  {k.items.map((p) => <li key={p.id}><ProductCard ctx={ctx} product={p} categories={categories} /></li>)}
                </ul>
              </section>
            ))}
            {other.length ? (
              <section id="cat-other" aria-labelledby="cat-other-h" style={{ marginTop: 36, scrollMarginTop: 90 }}>
                <h3 id="cat-other-h" className="block-h">{pr.t('otherCategory')}</h3>
                <ul className="scheme-grid">{other.map((p) => <li key={p.id}><ProductCard ctx={ctx} product={p} categories={categories} /></li>)}</ul>
              </section>
            ) : null}
          </section>
        )}
        <div style={{ marginTop: 32 }}><HowToBuy ctx={ctx} offices={offices} /></div>
        <section className="pd-sub" aria-labelledby="hb-h" style={{ marginTop: 48 }}>
          <SecHead id="hb-h" eyebrow={{ icon: 'handHeart', text: pr.t('howEyebrow') }} title={pr.t('howTitle')} te={pr.te('howTitle')} />
          <ol className="how3 plain">
            {[1, 2, 3].map((n) => <li key={n}><h3>{pr.t(`how${n}`)}</h3><p>{pr.t(`how${n}d`)}</p></li>)}
          </ol>
        </section>
        <Note>{pr.t('listingNote')}</Note>
      </div>
    </SiteShell>
  );
}
