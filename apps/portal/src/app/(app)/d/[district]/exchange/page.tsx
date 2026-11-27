import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { BATCH_STATUSES, resultCounts } from '@serp/db/exchange';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { formatDay, localName } from '@/lib/names';
import { BATCH_TONE, formatBytes, templateName } from '@/lib/exchange-view';
import { listBatches, requireExchange, type ExchangeSession } from '@/server/exchange';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('exchange'))('title') };
}

/** Batch history of the district, how imports work, and the limits. */
// helpKey: exchange.centre
export default async function ExchangePage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireExchange(district);
  return <Suspense fallback={<LoadingBlock />}><Batches s={s} district={district} /></Suspense>;
}

async function Batches({ s, district }: { s: ExchangeSession; district: string }) {
  const [t, locale, batches] = await Promise.all([getTranslations('exchange'), getLocale(), listBatches(s.be, district)]);
  const o = s.overview;
  const fmt = new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN');
  const root = `/d/${district}/exchange`;
  const districtName = localName(locale, o.district.name_en, o.district.name_te);
  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('intro', { district: districtName })}</p>
        </div>
        {o.can.run ? <Link href={`${root}/new`} className="btn btn-primary"><Icon name="upload" />{t('tabs.new')}</Link> : null}
      </div>

      <section className="card grid gap-2 p-4" aria-labelledby="rules-title">
        <h2 id="rules-title" className="font-semibold">{t('rulesTitle')}</h2>
        <ul className="grid list-disc gap-1 pl-5 text-sm">
          {(['approved', 'order', 'overwrite', 'rollback'] as const).map((k) => <li key={k}>{t(`rules.${k}`)}</li>)}
        </ul>
        <p className="text-xs text-muted">
          {t('limits', { rows: fmt.format(o.limits.max_rows), size: formatBytes(o.limits.max_bytes, locale), self: fmt.format(o.limits.self_max_rows) })}
        </p>
      </section>

      <section className="card" aria-labelledby="batches-title">
        <div className="flex flex-wrap items-center justify-between gap-2 border-b border-border-subtle px-4 py-3">
          <h2 id="batches-title" className="font-semibold">{t('batches.title')}</h2>
          <p className="flex flex-wrap gap-2 text-xs">
            {BATCH_STATUSES.filter((st) => (o.counts[st] ?? 0) > 0).map((st) => (
              <span key={st} className="pill" data-tone={BATCH_TONE[st]}>{t(`status.${st}`)}: {fmt.format(o.counts[st] ?? 0)}</span>
            ))}
          </p>
        </div>
        {batches.length === 0 ? (
          <div className="p-4"><EmptyState title={t('batches.empty')}><p>{t('batches.emptyBody')}</p></EmptyState></div>
        ) : (
          <div className="table-wrap" tabIndex={0} role="region" aria-labelledby="batches-title">
            <table className="data-table" data-testid="batch-table">
              <thead>
                <tr>
                  <th scope="col">{t('batches.file')}</th>
                  <th scope="col">{t('batches.template')}</th>
                  <th scope="col">{t('batches.source')}</th>
                  <th scope="col">{t('batches.status')}</th>
                  <th scope="col" className="text-right">{t('batches.rows')}</th>
                  <th scope="col">{t('batches.result')}</th>
                  <th scope="col">{t('batches.uploaded')}</th>
                </tr>
              </thead>
              <tbody>
                {batches.map((b) => {
                  const r = resultCounts(b.counts);
                  return (
                    <tr key={b.id}>
                      <td><Link href={`${root}/batches/${b.id}`} className="link font-medium break-all">{b.file_name}</Link></td>
                      <td>{templateName(b, locale)}</td>
                      <td>{localName(locale, b.source_name_en, b.source_name_te)}</td>
                      <td><span className="pill" data-tone={BATCH_TONE[b.status]} data-batch-status={b.status}>{t(`status.${b.status}`)}</span></td>
                      <td className="tabular text-right">{fmt.format(b.row_count)}</td>
                      <td className="text-sm">{r ? t('result.summary', { inserted: fmt.format(r.inserted), updated: fmt.format(r.updated), skipped: fmt.format(r.skipped) }) : '—'}</td>
                      <td className="whitespace-nowrap text-muted">
                        {formatDay(locale, b.created_at)}{b.created_by_name ? <span className="block text-xs">{t('batches.by', { name: b.created_by_name })}</span> : null}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </div>
  );
}
