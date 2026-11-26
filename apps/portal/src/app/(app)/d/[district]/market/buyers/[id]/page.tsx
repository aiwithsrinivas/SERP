import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { RevealContact } from '@/components/market/market-actions';
import { MarketNotices } from '@/components/market/market-bits';
import { MKT_PERMISSIONS } from '@/lib/market-view';
import { listBuyers, requireMarket } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('buyers.record') };
}

/** One buyer organisation: details and the contact (masked; shown on request and audited). Needs mkt.buyer.read. */
// helpKey: market.hub
export default async function BuyerPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<{ saved?: string }>;
}) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireMarket(district, MKT_PERMISSIONS.buyerRead);
  const [t, rows, q] = await Promise.all([getTranslations('market'), listBuyers(s.be, district, id), searchParams]);
  const b = rows[0];
  if (!b) notFound();
  const root = `/d/${district}/market/buyers`;
  const dash = '—';
  return (
    <div className="grid gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={root} className="link">{t('backTo', { section: t('tabs.buyers') })}</Link></nav>
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-2xl font-semibold">{b.name}</h1>
        <span className="pill" data-tone={b.record_status === 'active' ? 'ok' : 'bad'}>{b.record_status === 'active' ? t('buyers.active') : t('buyers.inactive')}</span>
      </div>
      <MarketNotices saved={q.saved} />
      <div className="grid gap-5 lg:grid-cols-2">
        <section className="card grid content-start gap-3 p-4" aria-labelledby="b-title">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <h2 id="b-title" className="font-semibold">{t('buyers.details')}</h2>
            {s.permissions.has(MKT_PERMISSIONS.buyerManage) ? <Link href={`${root}/${id}/edit`} className="btn btn-ghost btn-sm">{t('buyers.edit')}</Link> : null}
          </div>
          <dl className="dl-grid" data-testid="buyer-details">
            <div><dt>{t('buyers.fields.type')}</dt><dd>{t(`vocab.buyerType.${b.buyer_type}`)}</dd></div>
            <div><dt>{t('buyers.fields.place')}</dt><dd>{b.place ?? dash}</dd></div>
            <div><dt>{t('buyers.fields.website')}</dt><dd>{b.website ? <a className="link break-all" href={b.website} rel="noopener noreferrer">{b.website}</a> : dash}</dd></div>
            <div><dt>{t('tabs.enquiries')}</dt><dd className="tabular">{b.enquiries}</dd></div>
            <div><dt>{t('buyers.fields.notes')}</dt><dd className="whitespace-pre-line">{b.notes ?? dash}</dd></div>
          </dl>
        </section>
        <section className="card grid content-start gap-3 p-4" aria-labelledby="c-title">
          <h2 id="c-title" className="font-semibold">{t('shared.contact')}</h2>
          <RevealContact district={district} kind="buyer" id={b.id} masked={{ phone: b.contact_phone_masked, email: b.contact_email_masked }} />
        </section>
      </div>
    </div>
  );
}
