import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { LotStepForm, RemoveWithReason } from '@/components/market/market-actions';
import { MarketNotices, QuantityText } from '@/components/market/market-bits';
import { placeName } from '@/lib/agri-view';
import { canCheckLot, canEditLot, canPublishLot, MKT_PERMISSIONS, monthNames } from '@/lib/market-view';
import { formatDay } from '@/lib/names';
import { oneLot, requireMarket, type MarketSession } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('lot.tabs.overview') };
}

type Q = { saved?: string; done?: string; error?: string };

/**
 * Lot overview: what is offered (as checked), the internal place, and the two-step workflow (OPEN_DECISIONS #32): the APM
 * checks (mkt.lot.check; not their own last change), the PD publishes (mkt.lot.publish; not a lot they checked) or withdraws
 * with a reason. Buttons follow permission codes; the database decides again.
 */
// helpKey: market.hub
export default async function LotOverviewPage({ params, searchParams }: { params: Promise<{ district: string; id: string }>; searchParams: Promise<Q> }) {
  const { district, id } = await params;
  const s = await requireMarket(district);
  return <Suspense fallback={<LoadingBlock />}><Overview s={s} district={district} id={id} q={await searchParams} /></Suspense>;
}

async function Overview({ s, district, id, q }: { s: MarketSession; district: string; id: string; q: Q }) {
  const [t, locale, lot] = await Promise.all([getTranslations('market'), getLocale(), oneLot(s.be, district, id)]);
  if (!lot) notFound();
  const base = `/d/${district}/market/lots/${id}`;
  const dash = '—';
  const someone = t('history.someone');
  const canCheck = canCheckLot(s.permissions, lot);
  const canPublish = canPublishLot(s.permissions, lot);
  const checked = lot.verified_at !== null;
  return (
    <div className="grid gap-5">
      <MarketNotices saved={q.saved} done={q.done} error={q.error} />
      <section className="card grid gap-4 p-4" aria-labelledby="details-title">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h2 id="details-title" className="font-semibold">{t('lot.details')}</h2>
          {canEditLot(s.permissions, lot) ? <Link href={`${base}/edit`} className="btn btn-ghost btn-sm">{t('lot.edit')}</Link> : null}
        </div>
        <dl className="dl-grid" data-testid="lot-details">
          <div><dt>{t('lot.fields.commodity')}</dt><dd>{placeName(locale, lot.commodity_name_en, lot.commodity_name_te)} · {t(`vocab.kind.${lot.kind}`)}</dd></div>
          <div><dt>{t('lot.fields.variety')}</dt><dd>{lot.variety ?? dash}</dd></div>
          <div><dt>{t('lot.fields.quantity')}</dt><dd data-testid="lot-quantity"><QuantityText lot={lot} /></dd></div>
          <div><dt>{t('lot.fields.months')}</dt><dd>{monthNames(locale, lot.months).join(', ')} · {lot.season_year}</dd></div>
          <div><dt>{t('lot.fields.grade')}</dt><dd>{lot.grade ?? dash}</dd></div>
          <div><dt>{t('lot.fields.certifications')}</dt><dd>{lot.certifications.length ? lot.certifications.join(', ') : dash}</dd></div>
          <div><dt>{t('lot.fields.packing')}</dt><dd>{lot.packing ?? dash}</dd></div>
          <div><dt>{t('lot.fields.linkPage')}</dt><dd>{lot.link_page ?? dash}</dd></div>
        </dl>
        <div className="grid gap-2 rounded-[var(--radius-control)] border border-border-subtle p-3">
          <p className="text-sm font-semibold">{t('lot.fields.internal')}</p>
          <dl className="dl-grid">
            <div><dt>{t('lot.fields.mandal')}</dt><dd>{placeName(locale, lot.mandal_name_en, lot.mandal_name_te) || dash}</dd></div>
            <div><dt>{t('lot.fields.village')}</dt><dd>{lot.place_level === 'village' ? placeName(locale, lot.place_name_en, lot.place_name_te) : t('lot.wholeMandal')}</dd></div>
            <div><dt>{t('lots.producers')}</dt><dd><Link className="link" href={`${base}/producers`}>{t('lot.producerCount', { n: lot.producers })}</Link></dd></div>
            <div><dt>{t('tabs.enquiries')}</dt><dd className="tabular">{lot.enquiries}</dd></div>
            <div><dt>{t('lot.fields.notes')}</dt><dd className="whitespace-pre-line">{lot.notes ?? dash}</dd></div>
          </dl>
          <p className="text-xs text-muted">{t('lot.internalHint')}</p>
        </div>
      </section>

      <section className="card grid gap-4 p-4" aria-labelledby="workflow-title" data-testid="lot-workflow">
        <h2 id="workflow-title" className="font-semibold">{t('lot.workflow')}</h2>
        <ol className="mkt-steps">
          <li data-done={checked}>
            <p className="font-medium">{t('lot.stepCheck')}</p>
            <p className="text-sm text-muted" data-testid="check-status">
              {checked && lot.verified_at
                ? t('lot.checkedBy', { name: lot.verified_by_name ?? someone, date: formatDay(locale, lot.verified_at) })
                : t('lot.notChecked')}
            </p>
            {checked && lot.check_note ? <p className="text-sm">{t('lot.checkNote')}: {lot.check_note}</p> : null}
          </li>
          <li data-done={lot.status === 'published'}>
            <p className="font-medium">{t('lot.stepPublish')}</p>
            <p className="text-sm text-muted" data-testid="publish-status">
              {lot.status === 'published' && lot.published_at
                ? t('lot.publishedBy', { name: lot.published_by_name ?? someone, date: formatDay(locale, lot.published_at) })
                : lot.status === 'withdrawn' && lot.withdrawn_at
                  ? t('lot.withdrawnBy', { name: lot.withdrawn_by_name ?? someone, date: formatDay(locale, lot.withdrawn_at), reason: lot.withdrawn_reason ?? dash })
                  : t('lot.notPublished')}
            </p>
          </li>
        </ol>
        <div className="grid gap-4 sm:grid-cols-2">
          {canCheck ? (
            <LotStepForm district={district} id={lot.id} step="check" label={t('lot.check')} noteLabel={t('lot.checkNoteLabel')} testId="check-form" />
          ) : lot.status === 'draft' && !checked && lot.last_changed_by_me && s.permissions.has(MKT_PERMISSIONS.lotCheck) ? (
            <Notice tone="info">{t('lot.ownEntry')}</Notice>
          ) : null}
          {lot.status === 'draft' && checked && s.permissions.has(MKT_PERMISSIONS.lotCheck) ? (
            <LotStepForm district={district} id={lot.id} step="uncheck" label={t('lot.uncheck')} tone="ghost" testId="uncheck-form" />
          ) : null}
          {canPublish ? (
            <LotStepForm district={district} id={lot.id} step="publish" label={lot.status === 'withdrawn' ? t('lot.republish') : t('lot.publish')} testId="publish-form" />
          ) : lot.status !== 'published' && checked && lot.checked_by_me && s.permissions.has(MKT_PERMISSIONS.lotPublish) ? (
            <Notice tone="info">{t('lot.ownCheck')}</Notice>
          ) : null}
          {lot.status === 'published' && s.permissions.has(MKT_PERMISSIONS.lotPublish) ? (
            <LotStepForm district={district} id={lot.id} step="withdraw" label={t('lot.withdraw')} noteLabel={t('lot.withdrawReason')} noteRequired
              tone="danger" testId="withdraw-form" />
          ) : null}
        </div>
        {lot.status === 'published' ? <Notice tone="info">{t('lot.publishedNote')}</Notice> : null}
        {lot.status === 'draft' && !checked ? <p className="text-sm text-muted">{t('lot.checkHint')}</p> : null}
        {s.permissions.has(MKT_PERMISSIONS.lotUpdate) && lot.status !== 'published' ? (
          <div><RemoveWithReason kind="lot" district={district} id={lot.id} back={`/d/${district}/market/lots`} title={lot.code} /></div>
        ) : null}
      </section>
    </div>
  );
}
