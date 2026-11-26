import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { canChangeMatches, MKT_PRODUCER_LINK_ROLE, nextStages } from '@serp/db/market';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { MatchAddForm, NoteStepForm, RemoveWithReason, RevealContact, StageForm } from '@/components/market/market-actions';
import { MarketHistory, MarketNotices } from '@/components/market/market-bits';
import { placeName } from '@/lib/agri-view';
import { MKT_PERMISSIONS, PIPELINE, stageTone, tonnes } from '@/lib/market-view';
import { formatDay } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import { linkPicker, typeShorts } from '@/server/agri-links';
import { listLots, listMatches, marketHistory, oneEnquiry, requireMarket, type MarketSession } from '@/server/market';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('market'))('enquiry.title') };
}

type Q = { saved?: string; done?: string; error?: string };

/**
 * One enquiry: what the buyer asked, the contact (masked; shown on request and audited), the DRDA call-back check
 * (OPEN_DECISIONS #33), the matched producers (several = a combined order), the introduction (mkt.enquiry.reveal, ADR-19),
 * the later stages and the history.
 */
// helpKey: market.hub
export default async function EnquiryPage({ params, searchParams }: { params: Promise<{ district: string; id: string }>; searchParams: Promise<Q> }) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireMarket(district, MKT_PERMISSIONS.enquiryRead);
  return <Suspense fallback={<LoadingBlock />}><Enquiry s={s} district={district} id={id} q={await searchParams} /></Suspense>;
}

async function Enquiry({ s, district, id, q }: { s: MarketSession; district: string; id: string; q: Q }) {
  const [t, locale, e] = await Promise.all([getTranslations('market'), getLocale(), oneEnquiry(s.be, district, id)]);
  if (!e) notFound();
  const [matchRows, history, lots] = await Promise.all([
    listMatches(s.be, district, id), marketHistory(s.be, district, 'enquiry', id), listLots(s.be, district),
  ]);
  const root = `/d/${district}/market`;
  const self = `${root}/enquiries/${id}`;
  const dash = '—';
  const someone = t('history.someone');
  const can = (p: string) => s.permissions.has(p);
  const shorts = matchRows.length ? await typeShorts(s.be, locale) : new Map<string, string>();
  const canMatch = can(MKT_PERMISSIONS.enquiryMatch) && canChangeMatches(e.stage);
  const picker = canMatch && e.buyer_checked_at
    ? await linkPicker(s.be, district, locale, MKT_PRODUCER_LINK_ROLE, null, t('producers.notVisible')) : null;
  const stages = nextStages(e.stage).filter((st) => (st === 'closed' ? can(MKT_PERMISSIONS.enquiryUpdate) : can(MKT_PERMISSIONS.enquiryMatch)));
  const stepIndex = PIPELINE.indexOf(e.stage);
  return (
    <div className="grid gap-5">
      <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={`${root}/enquiries`} className="link">{t('backTo', { section: t('tabs.enquiries') })}</Link></nav>
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-2xl font-semibold">{e.organisation}</h1>
        <span className="pill" data-tone={stageTone(e.stage)} data-testid="enquiry-stage">{t(`vocab.stage.${e.stage}`)}</span>
      </div>
      <MarketNotices saved={q.saved} done={q.done} error={q.error} />
      <ol className="mkt-stage-bar" aria-label={t('enquiry.fields.stage')}>
        {PIPELINE.filter((st) => st !== 'closed').map((st, i) => (
          <li key={st} data-state={e.stage === 'closed' ? 'off' : i < stepIndex ? 'done' : i === stepIndex ? 'current' : 'todo'}
            aria-current={e.stage === st ? 'step' : undefined}>{t(`vocab.stage.${st}`)}</li>
        ))}
      </ol>

      <section className="card grid gap-4 p-4" aria-labelledby="ask-title">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <h2 id="ask-title" className="font-semibold">{t('enquiry.details')}</h2>
          {can(MKT_PERMISSIONS.enquiryUpdate) && e.stage !== 'closed' ? <Link href={`${self}/edit`} className="btn btn-ghost btn-sm">{t('enquiry.edit')}</Link> : null}
        </div>
        <dl className="dl-grid" data-testid="enquiry-details">
          <div><dt>{t('enquiry.fields.asked')}</dt><dd>{e.lot_id ? <Link className="link" href={`${root}/lots/${e.lot_id}`}><code>{e.lot_code}</code></Link> : null}
            <span className="block">{placeName(locale, e.commodity_name_en, e.commodity_name_te)}</span></dd></div>
          <div><dt>{t('enquiry.fields.quantity')}</dt><dd>{e.quantity_t === null ? dash : t('quantity.tonnes', { qty: tonnes(locale, e.quantity_t) })}</dd></div>
          <div><dt>{t('enquiry.fields.window')}</dt><dd>{e.preferred_from || e.preferred_to
            ? `${e.preferred_from ? formatDay(locale, e.preferred_from) : '…'} – ${e.preferred_to ? formatDay(locale, e.preferred_to) : '…'}` : dash}</dd></div>
          <div><dt>{t('enquiry.fields.deliveryPlace')}</dt><dd>{e.delivery_place ?? dash}</dd></div>
          <div><dt>{t('enquiry.fields.quality')}</dt><dd>{e.quality_requirements ?? dash}</dd></div>
          <div><dt>{t('buyers.fields.type')}</dt><dd>{t(`vocab.buyerType.${e.buyer_type}`)}</dd></div>
          <div><dt>{t('enquiry.fields.buyer')}</dt><dd>{e.buyer_id && e.buyer_name
            ? (can(MKT_PERMISSIONS.buyerRead) ? <Link className="link" href={`${root}/buyers/${e.buyer_id}`}>{e.buyer_name}</Link> : e.buyer_name) : dash}</dd></div>
          <div><dt>{t('enquiry.fields.channel')}</dt><dd>{t(`vocab.channel.${e.channel}`)} · {formatDay(locale, e.received_on)}</dd></div>
          <div><dt>{t('enquiry.fields.consentAt')}</dt><dd>{formatDay(locale, e.consent_at)}</dd></div>
          <div><dt>{t('enquiry.fields.notes')}</dt><dd className="whitespace-pre-line">{e.notes ?? dash}</dd></div>
        </dl>
      </section>

      <div className="grid gap-5 lg:grid-cols-2">
        <section className="card grid content-start gap-3 p-4" aria-labelledby="contact-title">
          <h2 id="contact-title" className="font-semibold">{t('shared.contact')}</h2>
          <RevealContact district={district} kind="enquiry" id={e.id}
            masked={{ name: e.contact_name_masked, phone: e.contact_phone_masked, email: e.contact_email_masked }} />
        </section>
        <section className="card grid content-start gap-3 p-4" aria-labelledby="check-title" data-testid="buyer-check">
          <h2 id="check-title" className="font-semibold">{t('enquiry.check')}</h2>
          <p className="text-sm text-muted">{t('enquiry.checkIntro')}</p>
          {e.buyer_checked_at ? (
            <p className="text-sm"><span className="pill" data-tone="ok">{t('enquiry.checked')}</span>{' '}
              {t('enquiry.checkedBy', { name: e.buyer_checked_by_name ?? someone, date: formatDay(locale, e.buyer_checked_at) })}
              {e.buyer_check_note ? <span className="block text-muted">{e.buyer_check_note}</span> : null}</p>
          ) : can(MKT_PERMISSIONS.enquiryUpdate) && e.stage !== 'closed' ? (
            <NoteStepForm district={district} id={e.id} kind="check_buyer" label={t('enquiry.recordCheck')} noteLabel={t('enquiry.checkNote')} testId="check-buyer-form" />
          ) : <p className="text-sm"><span className="pill" data-tone="warn">{t('enquiry.notChecked')}</span></p>}
        </section>
      </div>

      <section className="card grid gap-4 p-4" aria-labelledby="matches-title" id="matches">
        <div>
          <h2 id="matches-title" className="font-semibold">{t('matches.title')}</h2>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('matches.intro')}</p>
        </div>
        {matchRows.length === 0 ? <EmptyState title={t('matches.empty')}><p>{e.buyer_checked_at ? t('matches.emptyHint') : t('matches.checkFirst')}</p></EmptyState> : (
          <ScrollRegion label={t('matches.title')} card={false}>
            <table className="data-table" data-testid="match-table">
              <thead>
                <tr>
                  <th scope="col">{t('matches.producer')}</th>
                  <th scope="col">{t('lot.fields.mandal')}</th>
                  <th scope="col">{t('matches.lot')}</th>
                  <th scope="col">{t('matches.qty')}</th>
                  <th scope="col">{t('matches.by')}</th>
                  <th scope="col">{t('shared.actions')}</th>
                </tr>
              </thead>
              <tbody>
                {matchRows.map((m) => {
                  const name = m.name_en ? placeName(locale, m.name_en, m.name_te) : null;
                  return (
                    <tr key={m.id}>
                      <td>{name ? (can(permissionOf('institutions.registry')) ? <Link className="link" href={`/d/${district}/institutions/${m.institution_id}`}>{name}</Link> : name)
                        : <span className="text-muted">{t('producers.notVisible')}</span>}
                        {name && m.type_code ? <span className="pill ml-2 align-middle">{shorts.get(m.type_code) ?? m.type_code}</span> : null}</td>
                      <td>{placeName(locale, m.mandal_name_en, m.mandal_name_te) || dash}</td>
                      <td>{m.lot_code ? <code>{m.lot_code}</code> : dash}</td>
                      <td className="tabular">{m.qty_t === null ? dash : t('quantity.tonnes', { qty: tonnes(locale, m.qty_t) })}</td>
                      <td className="text-sm">{m.matched_by_name ?? someone}{m.matched_at ? ` · ${formatDay(locale, m.matched_at)}` : ''}</td>
                      <td>{canMatch ? <RemoveWithReason kind="match" district={district} id={m.id} back={self} title={name ?? m.institution_id} /> : dash}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </ScrollRegion>
        )}
        {matchRows.length > 0 ? <p className="text-sm text-muted" data-testid="match-total">{t('matches.total', { n: e.matches, qty: tonnes(locale, e.matched_t ?? 0) })}</p> : null}
        {picker ? (
          <MatchAddForm district={district} enquiryId={e.id} role={MKT_PRODUCER_LINK_ROLE} picker={picker}
            lots={lots.filter((l) => l.commodity_id === e.commodity_id).map((l) => ({ id: l.id, label: l.code }))} />
        ) : canMatch && !e.buyer_checked_at ? <Notice tone="info">{t('matches.checkFirst')}</Notice> : null}
      </section>

      <section className="card grid gap-3 p-4" aria-labelledby="intro-title" data-testid="introduce">
        <h2 id="intro-title" className="font-semibold">{t('enquiry.introduction')}</h2>
        <p className="text-sm text-muted">{t('enquiry.introductionIntro')}</p>
        {e.introduced_at ? (
          <p className="text-sm">{t('enquiry.introducedBy', { name: e.introduced_by_name ?? someone, date: formatDay(locale, e.introduced_at) })}</p>
        ) : e.stage === 'matched' && can(MKT_PERMISSIONS.enquiryReveal) && e.buyer_checked_at ? (
          <NoteStepForm district={district} id={e.id} kind="introduce" label={t('enquiry.introduce')} noteLabel={t('enquiry.introduceNote')} testId="introduce-form" />
        ) : e.stage === 'matched' && !can(MKT_PERMISSIONS.enquiryReveal) ? (
          <Notice tone="info">{t('enquiry.revealNeeded')}</Notice>
        ) : e.stage === 'enquiry' ? <p className="text-sm text-muted">{t('enquiry.matchFirst')}</p> : null}
      </section>

      {stages.length > 0 ? (
        <section className="card grid gap-3 p-4" aria-labelledby="stage-title">
          <h2 id="stage-title" className="font-semibold">{t('enquiry.stageTitle')}</h2>
          <StageForm district={district} id={e.id} stages={stages} />
        </section>
      ) : null}
      {e.stage === 'closed' ? <Notice tone="info">{t('enquiry.closedNote', { reason: e.closed_reason ?? dash })}</Notice> : null}

      <MarketHistory rows={history} />
    </div>
  );
}
