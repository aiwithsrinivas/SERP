import { getLocale, getTranslations } from 'next-intl/server';
import { CONTENT_STATUSES, type ContentStatus } from '@serp/db/website';
import type { ProductCategory, ProductItem } from '@serp/db/products';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColDistribution, type Tone } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { formatDay } from '@/lib/names';
import { categoryLabel, formatPrice, missingForReview, productGroups } from '@/lib/product-view';
import { pickText } from '@/lib/website-view';
import { StatusChip } from './status-chip';

const STATUS_TONE: Record<ContentStatus, Tone> = { draft: 'muted', in_review: 'warn', approved: 'info', published: 'ok', withdrawn: 'bad' };

/**
 * Products as the shared collection (no endless scrolling), grouped by CATEGORY in configuration order (DATABASE_DESIGN
 * §10.3), searchable, filterable by status and producer type, cards or table. Each card shows the status, the price or
 * "Price on request", what is still missing before review, and opens the item (edit page, where the guards apply) and its
 * preview. The wrapper keeps the test id `product-table`.
 */
export async function ProductTable({ rows, categories, base, previewBase }: {
  rows: ProductItem[]; categories: ProductCategory[]; base: string; previewBase: string;
}) {
  const [t, tc, locale] = await Promise.all([getTranslations('website'), getTranslations('collection'), getLocale()]);
  if (rows.length === 0) {
    return <EmptyState title={t('list.empty')}><p>{t('products.emptyHint')}</p></EmptyState>;
  }
  const groups = productGroups(categories, rows);
  const items: CollectionItem[] = rows.map((r) => {
    const title = pickText(locale, r.name_en, r.name_te) || t('list.untitled');
    const price = formatPrice(locale, r.price_inr);
    const priceText = price ? `${price}${r.unit_en ? ` / ${pickText(locale, r.unit_en, r.unit_te)}` : ''}` : t('products.priceOnRequest');
    const producer = r.producer_type ? t(`products.producerType.${r.producer_type}`) : t('products.notSet');
    const missing = r.status === 'draft' ? missingForReview(r) : [];
    const updated = `${formatDay(locale, r.updated_at)}${r.updated_by_name ? ` · ${t('list.by', { name: r.updated_by_name })}` : ''}`;
    return {
      id: r.id,
      group: r.category,
      search: [r.name_en, r.name_te ?? '', r.slug, categoryLabel(locale, categories, r.category), producer].join(' '),
      facets: { status: r.status, producer: r.producer_type ?? 'none' },
      sort: { updated: r.updated_at, name: title, order: r.sort_order },
      card: (
        <ColCard testId="item-card" data={{ status: r.status }} title={title} href={`${base}/${r.id}`} tone={STATUS_TONE[r.status]}
          chips={<>
            <StatusChip status={r.status} label={t(`status.${r.status}`)} />
            {r.source_system === 'drda_submission' ? <span className="pill" data-tone="info">{t('products.fromDrda')}</span> : null}
            {r.te_working_translation ? <span className="pill">{t('products.workingTe')}</span> : null}
          </>}
          meta={<>
            <span className="prd-price">{priceText}</span>
            <span>{t('products.fields.producerType')}: {producer}</span>
            {missing.length ? <span className="prd-missing">{t('products.missing', { list: missing.map((m) => t(`products.missingItem.${m}`)).join(', ') })}</span> : null}
            <span className="tabular">{updated}</span>
          </>}
          actions={<>
            <ColAction primary href={`${base}/${r.id}`} label={t('list.editLabel', { title })}>{t('list.edit')}</ColAction>
            <ColAction href={`${previewBase}/${r.id}`} label={t('list.previewLabel', { title })}>{t('list.preview')}</ColAction>
          </>} />
      ),
      cells: [
        { text: title, href: `${base}/${r.id}`, sub: r.slug },
        categoryLabel(locale, categories, r.category),
        priceText,
        producer,
        { text: t(`status.${r.status}`), tone: STATUS_TONE[r.status] },
        { text: formatDay(locale, r.updated_at), sub: r.updated_by_name ?? undefined },
      ],
    };
  });
  const presentStatus = CONTENT_STATUSES.filter((st) => rows.some((r) => r.status === st));
  const producers = [...new Set(rows.map((r) => r.producer_type ?? 'none'))];
  return (
    <div data-testid="product-table">
      <Collection id="website-products" testId="product-table-items" label={t('products.title')} level={2}
        groups={groups.map((g) => ({
          id: g, title: categoryLabel(locale, categories, g),
          subtitle: t('products.groupCount', { n: rows.filter((r) => r.category === g).length, published: rows.filter((r) => r.category === g && r.status === 'published').length }),
        }))}
        items={items} pageSize={12} open={groups.length <= 3 ? 'all' : 'first'}
        columns={[
          { label: t('list.name') }, { label: t('products.fields.category') }, { label: t('products.fields.price') },
          { label: t('products.fields.producerType') }, { label: t('statusLabel') }, { label: t('list.updated') },
        ]}
        sorts={[
          { id: 'order', label: t('products.sortOrder'), key: 'order', dir: 'asc' },
          { id: 'updated', label: tc('sortNewest'), key: 'updated', dir: 'desc' },
          { id: 'name', label: tc('sortName'), key: 'name', dir: 'asc' },
        ]}
        facets={[
          ...(presentStatus.length > 1 ? [{ id: 'status', label: t('statusLabel'), options: presentStatus.map((st) => ({ value: st, label: t(`status.${st}`) })) }] : []),
          ...(producers.length > 1 ? [{ id: 'producer', label: t('products.fields.producerType'),
            options: producers.map((p) => ({ value: p, label: p === 'none' ? t('products.notSet') : t(`products.producerType.${p}`) })) }] : []),
        ]}
        stats={<ColDistribution label={t('list.byStatus')}
          parts={CONTENT_STATUSES.map((st) => ({ label: t(`status.${st}`), n: rows.filter((r) => r.status === st).length, tone: STATUS_TONE[st] }))} />} />
    </div>
  );
}
