import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { ENQUIRY_STAGES } from '@serp/db/market';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColStats } from '@/components/collection/parts';
import { matches, placeName } from '@/lib/agri-view';
import { MKT_PERMISSIONS, stageTone, tonnes } from '@/lib/market-view';
import { formatDay } from '@/lib/names';
import { listEnquiries, requireMarket, type MarketSession } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('enquiries.title') };
}

type Filters = { q?: string; stage?: string };

/**
 * Purchase enquiries (staff-entered from calls, e-mails and letters; no public form in slice 1). District level: only
 * holders of mkt.enquiry.read district-wide see them. Contacts are MASKED here; the record shows them on request (audited).
 */
// helpKey: market.hub
export default async function EnquiriesPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<Filters> }) {
  const { district } = await params;
  const s = await requireMarket(district, MKT_PERMISSIONS.enquiryRead);
  return <Suspense fallback={<LoadingBlock />}><Enquiries s={s} district={district} f={await searchParams} /></Suspense>;
}

async function Enquiries({ s, district, f }: { s: MarketSession; district: string; f: Filters }) {
  const [t, locale, rows] = await Promise.all([getTranslations('market'), getLocale(), listEnquiries(s.be, district)]);
  const root = `/d/${district}/market`;
  const shown = rows.filter((r) => matches(f.q ?? '', r.organisation, r.lot_code, r.commodity_name_en, r.commodity_name_te, r.buyer_name)
    && (!f.stage || r.stage === f.stage));
  const filtered = Boolean(f.q || f.stage);
  const canEdit = s.permissions.has(MKT_PERMISSIONS.enquiryUpdate);
  const groups = ENQUIRY_STAGES.filter((st) => shown.some((r) => r.stage === st)).map((st) => ({
    id: st, title: t(`vocab.stage.${st}`), subtitle: t('enquiries.caption', { n: shown.filter((r) => r.stage === st).length }),
  }));
  const items: CollectionItem[] = shown.map((r) => {
    const asked = r.lot_code ?? placeName(locale, r.commodity_name_en, r.commodity_name_te);
    const contact = [r.contact_phone_masked, r.contact_email_masked].filter(Boolean).join(' · ') || '—';
    const qty = r.quantity_t === null ? '—' : t('quantity.tonnes', { qty: tonnes(locale, r.quantity_t) });
    const edit = canEdit && r.stage !== 'closed'
      ? <ColAction href={`${root}/enquiries/${r.id}/edit`} testId="enquiry-edit" label={t('shared.editLabel', { title: r.organisation })}>{t('shared.edit')}</ColAction> : null;
    return {
      id: r.id,
      group: r.stage,
      sort: { received: r.received_on, organisation: r.organisation, quantity: r.quantity_t },
      card: (
        <ColCard testId="enquiry-card" data={{ stage: r.stage }} title={r.organisation} href={`${root}/enquiries/${r.id}`}
          titleNote={t(`vocab.buyerType.${r.buyer_type}`)} tone={stageTone(r.stage)}
          chips={<span className="pill" data-tone={stageTone(r.stage)}>{t(`vocab.stage.${r.stage}`)}</span>}
          value={qty}
          meta={<>
            <span>{t('enquiry.fields.asked')}: {asked}</span>
            <span data-testid="masked-contact">{t('shared.contact')}: {contact}</span>
          </>}
          footer={<>
            <span>{t('enquiry.fields.received')}: {formatDay(locale, r.received_on)}</span>
            {r.stage === 'enquiry' && !r.buyer_checked_at ? <span>{t('enquiry.notCheckedShort')}</span> : null}
          </>}
          actions={<><ColAction href={`${root}/enquiries/${r.id}`} label={t('cards.openOf', { title: r.organisation })}>{t('cards.open')}</ColAction>{edit}</>} />
      ),
      row: (
        <tr>
          <td>
            <Link href={`${root}/enquiries/${r.id}`} className="link font-medium">{r.organisation}</Link>
            <span className="block text-xs text-muted">{t(`vocab.buyerType.${r.buyer_type}`)}</span>
          </td>
          <td>{r.lot_code ? <code>{r.lot_code}</code> : asked}</td>
          <td className="tabular">{qty}</td>
          <td className="text-sm">{contact}</td>
          <td>{formatDay(locale, r.received_on)}</td>
          <td>
            <span className="pill" data-tone={stageTone(r.stage)}>{t(`vocab.stage.${r.stage}`)}</span>
            {r.stage === 'enquiry' && !r.buyer_checked_at ? <span className="block text-xs text-muted">{t('enquiry.notCheckedShort')}</span> : null}
          </td>
          <td>{edit}</td>
        </tr>
      ),
    };
  });
  const columns = [
    { label: t('enquiry.fields.organisation') }, { label: t('enquiry.fields.asked') }, { label: t('enquiry.fields.quantity') },
    { label: t('shared.contact') }, { label: t('enquiry.fields.received') }, { label: t('enquiry.fields.stage') }, { label: t('shared.actions') },
  ];
  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('enquiries.title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('enquiries.intro')}</p>
        </div>
        {s.permissions.has(MKT_PERMISSIONS.enquiryCreate) && s.overview.commodities > 0
          ? <Link href={`${root}/enquiries/new`} className="btn btn-primary"><Icon name="plus" />{t('enquiries.new')}</Link> : null}
      </div>
      {rows.length > 0 ? (
        <form method="get" className="card filters p-4" role="search" aria-label={t('filters.label')}>
          <div className="grid gap-1.5">
            <label htmlFor="flt-q" className="text-sm font-medium">{t('filters.search')}</label>
            <input id="flt-q" name="q" className="input" defaultValue={f.q ?? ''} />
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="flt-stage" className="text-sm font-medium">{t('enquiry.fields.stage')}</label>
            <select id="flt-stage" name="stage" className="input" defaultValue={f.stage ?? ''}>
              <option value="">{t('filters.all')}</option>
              {ENQUIRY_STAGES.map((v) => <option key={v} value={v}>{t(`vocab.stage.${v}`)}</option>)}
            </select>
          </div>
          <div className="flex flex-wrap gap-2">
            <button type="submit" className="btn btn-primary">{t('filters.apply')}</button>
            {filtered ? <Link href={`${root}/enquiries`} className="btn btn-ghost">{t('filters.clear')}</Link> : null}
          </div>
        </form>
      ) : null}
      {rows.length === 0 ? (
        <EmptyState title={t('enquiries.empty')}><p>{t('enquiries.emptyHint')}</p></EmptyState>
      ) : shown.length === 0 ? (
        <EmptyState title={t('filters.none')}><p>{t('filters.noneHint')}</p></EmptyState>
      ) : (
        <div data-testid="enquiry-table">
          <Collection id="market-enquiries" testId="enquiries" label={t('enquiries.title')} level={2} search={false} pageSize={9} open="all"
            groups={groups} items={items} columns={columns}
            sorts={[
              { id: 'received', label: t('cards.sortReceived'), key: 'received', dir: 'desc' },
              { id: 'organisation', label: t('cards.sortOrganisation'), key: 'organisation', dir: 'asc' },
              { id: 'quantity', label: t('cards.sortQuantity'), key: 'quantity', dir: 'desc' },
            ]}
            stats={<ColStats items={[{ label: t('cards.enquiries'), value: shown.length }]} />} />
        </div>
      )}
    </div>
  );
}
