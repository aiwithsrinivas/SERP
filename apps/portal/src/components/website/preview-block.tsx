import type { ReactNode } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { paragraphs, type OfficeItem, type PageItem, type PersonItem, type PostItem } from '@serp/db/website';
import type { ProductCategory, ProductItem } from '@serp/db/products';
import { formatDay } from '@/lib/names';
import { categoryLabel, formatPrice } from '@/lib/product-view';

/**
 * Read-only preview of one item as a public page block, in one language. Plain text only (OPEN_DECISIONS #50): React
 * renders the paragraphs; no HTML from the database is ever injected. Staff only; drafts are never on the public site.
 */
export type PreviewItem =
  | { type: 'office'; item: OfficeItem }
  | { type: 'person'; item: PersonItem }
  | { type: 'post'; item: PostItem }
  | { type: 'page'; item: PageItem }
  | { type: 'product'; item: ProductItem; categories: ProductCategory[] };

const pick = (lang: 'te' | 'en', en: string | null | undefined, te: string | null | undefined) => (lang === 'te' ? te : en) ?? null;

function Body({ text }: { text: string | null }) {
  return <>{paragraphs(text).map((p, i) => <p key={i}>{p}</p>)}</>;
}

/** A labelled line; the label is interface text, so it carries the interface language. */
function Row({ label, ui, children }: { label: string; ui: string; children: ReactNode }) {
  return <p className="meta"><span className="font-semibold" lang={ui}>{label}: </span>{children}</p>;
}

export async function PreviewBlock({ preview, lang, heading }: { preview: PreviewItem; lang: 'te' | 'en'; heading: string }) {
  const [t, uiLocale] = await Promise.all([getTranslations('website'), getLocale()]);
  let title: string | null;
  let content: ReactNode;
  if (preview.type === 'office') {
    const o = preview.item;
    title = pick(lang, o.name_en, o.name_te);
    content = (
      <>
        {pick(lang, o.address_en, o.address_te) ? <p className="whitespace-pre-line">{pick(lang, o.address_en, o.address_te)}</p> : null}
        {o.phone ? <Row ui={uiLocale} label={t('preview.phone')}>{o.phone}</Row> : null}
        {o.email ? <Row ui={uiLocale} label={t('preview.email')}>{o.email}</Row> : null}
        {pick(lang, o.hours_en, o.hours_te) ? <Row ui={uiLocale} label={t('preview.hours')}>{pick(lang, o.hours_en, o.hours_te)}</Row> : null}
        {pick(lang, o.services_en, o.services_te) ? <Row ui={uiLocale} label={t('preview.services')}>{pick(lang, o.services_en, o.services_te)}</Row> : null}
      </>
    );
  } else if (preview.type === 'person') {
    const p = preview.item;
    const name = pick(lang, p.name_en, p.name_te);
    title = pick(lang, p.designation_en, p.designation_te);
    content = (
      <>
        <p className="lead">{name ?? t('preview.designationOnly')}</p>
        {pick(lang, p.organisation_en, p.organisation_te) ? <p className="meta">{pick(lang, p.organisation_en, p.organisation_te)}</p> : null}
        {p.office_phone ? <Row ui={uiLocale} label={t('preview.phone')}>{p.office_phone}</Row> : null}
      </>
    );
  } else if (preview.type === 'post') {
    const p = preview.item;
    title = pick(lang, p.title_en, p.title_te);
    content = (
      <>
        <p className="meta">{t(`updates.kind.${p.kind}`)}{p.issued_on ? ` · ${t('preview.issuedOn')} ${formatDay(lang, p.issued_on)}` : ''}</p>
        {pick(lang, p.summary_en, p.summary_te) ? <p className="lead">{pick(lang, p.summary_en, p.summary_te)}</p> : null}
        <Body text={pick(lang, p.body_en, p.body_te)} />
        {p.event_starts_at ? <Row ui={uiLocale} label={t('preview.when')}>{formatDay(lang, p.event_starts_at)}</Row> : null}
        {pick(lang, p.place_en, p.place_te) ? <Row ui={uiLocale} label={t('preview.place')}>{pick(lang, p.place_en, p.place_te)}</Row> : null}
        {p.last_date ? <Row ui={uiLocale} label={t('preview.lastDate')}>{formatDay(lang, p.last_date)}</Row> : null}
        {p.reference_no ? <Row ui={uiLocale} label={t('preview.reference')}>{p.reference_no}</Row> : null}
      </>
    );
  } else if (preview.type === 'product') {
    const p = preview.item;
    const price = formatPrice(lang, p.price_inr);
    const unit = pick(lang, p.unit_en, p.unit_te) ?? p.unit_en;
    title = pick(lang, p.name_en, p.name_te);
    content = (
      <>
        <p className="meta">{categoryLabel(lang, preview.categories, p.category)}</p>
        {pick(lang, p.description_en, p.description_te) ? <p className="lead">{pick(lang, p.description_en, p.description_te)}</p> : null}
        <Row ui={uiLocale} label={t('products.fields.price')}>{price ? `${price}${unit ? ` / ${unit}` : ''}` : t('products.priceOnRequest')}</Row>
        {pick(lang, p.min_order_en, p.min_order_te) ? <Row ui={uiLocale} label={t('products.fields.minOrder')}>{pick(lang, p.min_order_en, p.min_order_te)}</Row> : null}
        {pick(lang, p.availability_en, p.availability_te) ? <Row ui={uiLocale} label={t('products.fields.availability')}>{pick(lang, p.availability_en, p.availability_te)}</Row> : null}
        <Row ui={uiLocale} label={t('products.fields.producerType')}>{p.producer_type ? t(`products.producerType.${p.producer_type}`) : t('products.notSet')}</Row>
        {pick(lang, p.note_en, p.note_te) ? <Row ui={uiLocale} label={t('products.fields.note')}>{pick(lang, p.note_en, p.note_te)}</Row> : null}
        <p className="meta" lang={uiLocale}>{t('products.previewHidden')}</p>
      </>
    );
  } else {
    const p = preview.item;
    title = pick(lang, p.title_en, p.title_te);
    content = (
      <>
        {pick(lang, p.summary_en, p.summary_te) ? <p className="lead">{pick(lang, p.summary_en, p.summary_te)}</p> : null}
        <Body text={pick(lang, p.body_en, p.body_te)} />
      </>
    );
  }
  return (
    <section aria-label={heading} className="grid gap-2">
      <h2 className="text-sm font-semibold text-muted">{heading}</h2>
      <article className="site-preview grid gap-3" lang={lang} data-testid={`preview-${lang}`}>
        {title ? <h3>{title}</h3> : <p className="meta" lang={uiLocale}>{t('preview.missing')}</p>}
        {title ? content : null}
      </article>
    </section>
  );
}
