import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { PRODUCT_PRODUCER_LINK_ROLE } from '@serp/db/products';
import { ProductDelete } from '@/components/audit/recycle-forms';
import { Notice } from '@/components/notice';
import { ItemDetail } from '@/components/website/item-detail';
import { ProductForm } from '@/components/website/product-form';
import { categoryLabel, missingForReview } from '@/lib/product-view';
import { todayIST } from '@/lib/website-forms';
import { canEdit, pickText } from '@/lib/website-view';
import { linkPicker } from '@/server/agri-links';
import { listProducts, productCategories } from '@/server/products';
import { requireWebsite } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('products.title') };
}

/** One product. RLS: not visible = 404. The producer group is internal; the public site shows its type and the district only. */
// helpKey: content.products
export default async function ProductPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<{ saved?: string; done?: string; error?: string }>;
}) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireWebsite(district);
  const [t, locale, rows, categories, q] = await Promise.all([
    getTranslations('website'), getLocale(), listProducts(s.be, district, id), productCategories(s.be, district), searchParams,
  ]);
  const item = rows[0];
  if (!item) notFound();
  const readOnly = !canEdit(s.permissions, item.status);
  const current = item.producer_institution_id ? {
    id: item.producer_institution_id, name: item.producer_name_en ? pickText(locale, item.producer_name_en, item.producer_name_te) : null,
    typeCode: item.producer_type, officialCode: item.producer_official_code, status: null, visible: Boolean(item.producer_name_en),
  } : null;
  const producer = s.permissions.has('inst.institution.read') && !readOnly
    ? await linkPicker(s.be, district, locale, PRODUCT_PRODUCER_LINK_ROLE, current, t('products.producerHidden')) : null;
  const missing = item.status === 'draft' ? missingForReview(item) : [];
  // Delete (into the recycle bin): a draft or withdrawn product the user may edit; the database checks both again.
  const deletable = !readOnly && (item.status === 'draft' || item.status === 'withdrawn');
  const td = deletable ? await getTranslations('recycleBin.productDelete') : null;
  return (
    <div className="grid gap-5">
      {missing.length ? (
        <Notice tone="warn">{t('products.missing', { list: missing.map((m) => t(`products.missingItem.${m}`)).join(', ') })}</Notice>
      ) : null}
      <ItemDetail s={s} district={district} type="product" id={item.id} title={pickText(locale, item.name_en, item.name_te)}
        status={item.status} saved={q.saved} done={q.done} error={q.error}
        form={<ProductForm key={`${item.id}-${item.row_version}`} district={district} item={item} readOnly={readOnly} producer={producer}
          today={todayIST()} categories={categories.map((c) => ({ value: c.key, label: categoryLabel(locale, categories, c.key) }))} />} />
      {deletable && td ? (
        <section className="card grid gap-2 p-4" aria-labelledby="delete-product">
          <h2 id="delete-product" className="font-semibold">{td('title')}</h2>
          <p className="text-sm text-muted">{td('intro')}</p>
          <ProductDelete district={district} id={item.id} />
        </section>
      ) : null}
    </div>
  );
}
