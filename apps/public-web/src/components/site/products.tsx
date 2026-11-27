import { formatNumber } from '@serp/i18n';
import { productPage, type OfficeRow, type PublicProduct, type PublicProductCategory } from '@serp/db';
import { Art } from '@/components/art';
import { Icon } from '@/components/icon';
import { pick, storageUrl } from '@/lib/content';
import { productLook } from '@/lib/products';
import { sitePath } from '@/lib/site-routing';
import { storageOrigin } from '@/server/backend';
import { texts } from '@/server/i18n';
import { href, type SiteContext } from '@/server/site';
import { districtName, helplineOf } from './chrome';

/**
 * "Buy from SHGs" products (DATABASE_DESIGN §10.3), server components only (no script, JS budget unchanged). Every field
 * comes from public_site.products: name, category, unit, the price as the group lists it (or "Price on request from the
 * DRDA"), producer TYPE and the district. Never the producer group, its mandal or village (ADR-19). No form: buyers
 * contact the DRDA (CLAUDE.md principle 10).
 */
export { productLook };

export const productHref = (ctx: SiteContext, slug: string) => sitePath(ctx.base, ctx.locale, productPage(slug));

export function categoryName(ctx: SiteContext, categories: PublicProductCategory[], key: string, other: string): string {
  const c = categories.find((x) => x.key === key);
  return c ? pick(ctx.locale, c.name_en, c.name_te) || key : other;
}

export async function productTexts(ctx: SiteContext, p: PublicProduct) {
  const pr = await texts(ctx.locale, 'site.products');
  const unit = pick(ctx.locale, p.unit_en, p.unit_te);
  const price = p.price_inr === null ? null
    : `₹${formatNumber(p.price_inr, ctx.locale, { maximumFractionDigits: 2, minimumFractionDigits: Number.isInteger(p.price_inr) ? 0 : 2 })}`;
  return {
    pr,
    name: pick(ctx.locale, p.name_en, p.name_te),
    price,
    unit: unit || null,
    priceLine: price ? (unit ? pr.t('pricePer', { price, unit }) : price) : pr.t('priceOnRequest'),
    who: pr.t('who', { type: p.producer_type ? pr.t(`type.${p.producer_type}`) : pr.t('typeGroup'), district: districtName(ctx) }),
    description: pick(ctx.locale, p.description_en, p.description_te) || null,
    minOrder: pick(ctx.locale, p.min_order_en, p.min_order_te) || null,
    availability: pick(ctx.locale, p.availability_en, p.availability_te) || null,
    note: pick(ctx.locale, p.note_en, p.note_te) || null,
    image: storageUrl(storageOrigin(), p.image_bucket, p.image_path),
  };
}

/** One product card (approved design .scheme-card with .pd-price): the title links to the product page. */
export async function ProductCard({ ctx, product, categories }: { ctx: SiteContext; product: PublicProduct; categories: PublicProductCategory[] }) {
  const x = await productTexts(ctx, product);
  const c = categories.find((k) => k.key === product.category);
  const look = productLook(c);
  return (
    <article className={`scheme-card tone-${look.tone}`} data-product={product.slug}>
      <div className="sc-art" aria-hidden="true">
        <span className="sc-disc" />
        {x.image
          ? <img src={x.image} alt="" width={product.image_width ?? 240} height={product.image_height ?? 280} loading="lazy" />
          : <Art name={look.art} />}
      </div>
      <div className="sc-body">
        <p className="sc-cat"><Icon name={look.icon} size={16} />{categoryName(ctx, categories, product.category, x.pr.t('otherCategory'))}</p>
        <h3 className="sc-title"><a href={productHref(ctx, product.slug)}>{x.name}</a></h3>
        {x.description ? <p className="sc-d">{x.description}</p> : null}
        <p className="pd-price" data-testid="product-price">
          {x.price ? <>{x.price}{x.unit ? <span> {x.pr.t('per')} {x.unit}</span> : null}</> : <span>{x.pr.t('priceOnRequest')}</span>}
        </p>
        <p className="sc-who"><Icon name="users" size={16} /><span>{x.who}</span></p>
        <span className="sc-link" aria-hidden="true">{x.pr.t('details')} <Icon name="arrowRight" size={18} /></span>
      </div>
    </article>
  );
}

/**
 * "How to buy": contact the DRDA (helpline from the site settings, the published DRDA office e-mail), with the product
 * name; bulk buyers are sent to For buyers. No enquiry form (CLAUDE.md principle 10, OPEN_DECISIONS #141).
 */
export async function HowToBuy({ ctx, offices, productName }: { ctx: SiteContext; offices: OfficeRow[]; productName?: string }) {
  const pr = await texts(ctx.locale, 'site.products');
  const tel = helplineOf(ctx);
  const email = offices.find((o) => o.kind === 'drda' && o.email)?.email ?? null;
  return (
    <>
    <div className="place-card" data-testid="product-contact">
      <span className="ic-tile"><Icon name="headset" size={26} /></span>
      <div>
        <h3>{pr.t('buyTitle')}</h3>
        <p>{productName ? pr.t('buyBody', { name: productName }) : pr.t('buyBodyList')}</p>
        <ul className="plain" style={{ display: 'grid', gap: 6, margin: '10px 0 0', padding: 0, listStyle: 'none' }}>
          {tel ? <li><Icon name="phone" size={16} /> {pr.t('helpline')}: <a href={`tel:${tel}`}>{tel}</a></li> : null}
          {email ? <li><Icon name="mail" size={16} /> {pr.t('email')}: <a href={`mailto:${email}`}>{email}</a></li> : null}
        </ul>
      </div>
      <a className="btn btn-outline pd-btn" href={href(ctx, 'contact')}>{pr.t('contactPage')} <Icon name="arrowRight" size={18} /></a>
    </div>
    <p className="note-line"><a className="more" style={{ whiteSpace: 'normal' }} href={href(ctx, 'for-buyers')}>{pr.t('bulk')} <Icon name="arrowRight" size={18} /></a></p>
    </>
  );
}
