import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getTranslations } from 'next-intl/server';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { ProductTable } from '@/components/website/product-table';
import { canCreateDistrict } from '@/lib/website-view';
import { listProducts, productCategories } from '@/server/products';
import { requireWebsite, type WebsiteSession } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('products.title') };
}

/**
 * Products (DATABASE_DESIGN §10.3): SHG / FPO / VO products for the public "Buy from SHGs" pages, grouped by the
 * configured categories. Same workflow as every Website Manager item: draft, in review, approved (PD), published (DA).
 */
// helpKey: content.products
export default async function ProductsPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireWebsite(district);
  return <Suspense fallback={<LoadingBlock />}><Products s={s} district={district} /></Suspense>;
}

async function Products({ s, district }: { s: WebsiteSession; district: string }) {
  const [t, rows, categories] = await Promise.all([getTranslations('website'), listProducts(s.be, district), productCategories(s.be, district)]);
  const root = `/d/${district}/website`;
  return (
    <div className="grid gap-5" data-help-key="content.products">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('products.title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('products.intro')}</p>
        </div>
        {canCreateDistrict(s.permissions, s.overview)
          ? <Link href={`${root}/products/new`} className="btn btn-primary"><Icon name="plus" />{t('products.new')}</Link> : null}
      </div>
      <ProductTable rows={rows} categories={categories} base={`${root}/products`} previewBase={`${root}/preview/product`} />
    </div>
  );
}
