import type { Metadata } from 'next';
import Link from 'next/link';
import { getLocale, getTranslations } from 'next-intl/server';
import { PRODUCT_PRODUCER_LINK_ROLE } from '@serp/db/products';
import { EmptyState } from '@/components/empty-state';
import { ProductForm } from '@/components/website/product-form';
import { categoryLabel } from '@/lib/product-view';
import { todayIST } from '@/lib/website-forms';
import { canCreateDistrict, WEBSITE_PERMISSIONS } from '@/lib/website-view';
import { linkPicker } from '@/server/agri-links';
import { productCategories } from '@/server/products';
import { requireWebsite } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('products.new') };
}

/** Add a product (content.page.create, district level). Nothing is pre-filled: price, unit and minimum order start empty. */
// helpKey: content.products
export default async function NewProductPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireWebsite(district, WEBSITE_PERMISSIONS.create);
  const [t, locale, categories] = await Promise.all([getTranslations('website'), getLocale(), productCategories(s.be, district)]);
  const producer = s.permissions.has('inst.institution.read')
    ? await linkPicker(s.be, district, locale, PRODUCT_PRODUCER_LINK_ROLE, null, t('products.producerHidden')) : null;
  return (
    <div className="grid max-w-5xl gap-5">
      <nav aria-label="breadcrumb" className="text-sm">
        <Link href={`/d/${district}/website/products`} className="link">{t('form.back', { section: t('tabs.products') })}</Link>
      </nav>
      <h1 className="text-2xl font-semibold">{t('products.new')}</h1>
      {canCreateDistrict(s.permissions, s.overview)
        ? (
          <div className="card p-4">
            <ProductForm district={district} item={null} readOnly={false} producer={producer} today={todayIST()}
              categories={categories.map((c) => ({ value: c.key, label: categoryLabel(locale, categories, c.key) }))} />
          </div>
        )
        : <EmptyState title={t('form.noCreate')}><p>{t('products.districtOnly')}</p></EmptyState>}
    </div>
  );
}
