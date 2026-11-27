import { getLocale, getTranslations } from 'next-intl/server';
import type { LotStatus, MarketHistoryEvent, PublicLot } from '@serp/db/market';
import { EmptyState } from '@/components/empty-state';
import { Notice } from '@/components/notice';
import { marketDoneParam, marketErrorParam } from '@/lib/market-forms';
import { lotState, lotStatusTone, monthNames, quantityParts } from '@/lib/market-view';
import { localName } from '@/lib/names';

/** The outcome of the last save or step, from the query string (only known keys are shown). */
export async function MarketNotices({ saved, done, error }: { saved?: string; done?: string; error?: string }) {
  const t = await getTranslations();
  const ok = marketDoneParam(done);
  const refused = marketErrorParam(error);
  return (
    <>
      {saved === '1' ? <Notice tone="ok">{t('market.shared.saved')}</Notice> : null}
      {ok ? <Notice tone="ok">{t(ok)}</Notice> : null}
      {refused ? <Notice tone="error">{t(refused)}</Notice> : null}
    </>
  );
}

/** Lot state pill: to check · checked · published · withdrawn (text, not colour alone). */
export async function LotStatePill({ status, checked }: { status: LotStatus; checked: boolean }) {
  const t = await getTranslations('market');
  const state = lotState(status, checked);
  return <span className="pill" data-tone={lotStatusTone(status, checked)} data-state={state}>{t(`vocab.lotState.${state}`)}</span>;
}

/** The quantity sentence buyers read: "40–60 t expected", "In stock now: 12 t", or the capacity of a service. */
export async function QuantityText({ lot }: { lot: Pick<PublicLot, 'kind' | 'stage' | 'qty_low_t' | 'qty_high_t' | 'qty_t' | 'capacity_text' | 'qty_per'> }) {
  const [t, locale] = await Promise.all([getTranslations('market'), getLocale()]);
  const q = quantityParts(locale, lot);
  const per = lot.qty_per ? ` ${t(`vocab.qtyPerShort.${lot.qty_per}`)}` : '';
  if (q.kind === 'range') return <>{t('quantity.range', { low: q.low, high: q.high })}{per}</>;
  if (q.kind === 'exact') return <>{t('quantity.exact', { qty: q.qty })}{per}</>;
  if (q.kind === 'capacity') return <>{q.text}</>;
  return <>—</>;
}

/**
 * The lot as the public "For buyers" pages show it (same projection as public_site.buyer_lots): no producer, place, note
 * or staff name. Staff preview it before publishing.
 */
export async function PublicLotCard({ lot, districtNameEn, districtNameTe }: { lot: PublicLot; districtNameEn: string; districtNameTe: string | null }) {
  const [t, locale] = await Promise.all([getTranslations('market'), getLocale()]);
  const where = lot.location_level === 'district'
    ? t('preview.inDistrict', { district: localName(locale, lot.location_name_en ?? districtNameEn, lot.location_name_te ?? districtNameTe) })
    : t('preview.inState');
  return (
    <article className="card mkt-preview grid gap-3 p-4" aria-labelledby="preview-title" data-testid="public-preview">
      <p className="text-xs uppercase tracking-wide text-muted">{t(`vocab.kind.${lot.kind}`)} · <code>{lot.code}</code></p>
      <h3 id="preview-title" className="text-lg font-semibold">
        {localName(locale, lot.commodity_name_en, lot.commodity_name_te)}{lot.variety ? ` · ${lot.variety}` : ''}
      </h3>
      <dl className="dl-grid">
        <div><dt>{t('preview.quantity')}</dt><dd><QuantityText lot={lot} /></dd></div>
        <div><dt>{t('preview.window')}</dt><dd>{monthNames(locale, lot.months).join(', ') || '—'} {lot.season_year}</dd></div>
        <div><dt>{t('preview.grade')}</dt><dd>{lot.grade ?? '—'}</dd></div>
        <div><dt>{t('preview.certifications')}</dt><dd>{lot.certifications.length ? lot.certifications.join(', ') : '—'}</dd></div>
        <div><dt>{t('preview.packing')}</dt><dd>{lot.packing ?? '—'}</dd></div>
        <div><dt>{t('preview.where')}</dt><dd>{where}</dd></div>
      </dl>
      <p className="text-sm text-muted">{t('preview.producerHidden')}</p>
    </article>
  );
}

/** "Who did what and when" for a lot or an enquiry, from the audit log (newest first; changed fields named, never values). */
export async function MarketHistory({ rows }: { rows: MarketHistoryEvent[] }) {
  const [t, locale] = await Promise.all([getTranslations('market'), getLocale()]);
  const when = new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Kolkata' });
  const label = (r: MarketHistoryEvent) => (r.event === 'stage' && r.note && t.has(`vocab.stage.${r.note}`)
    ? t('history.stage', { stage: t(`vocab.stage.${r.note}`) }) : t(`history.${r.event}`));
  return (
    <section className="card" aria-labelledby="history-title">
      <h2 id="history-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('history.title')}</h2>
      {rows.length === 0 ? <div className="p-4"><EmptyState title={t('history.empty')} /></div> : (
        <ol data-testid="history">
          {rows.map((r, i) => (
            <li key={`${r.at}-${r.item_id}-${i}`} className="grid gap-1 border-b border-border-subtle px-4 py-3 last:border-b-0">
              <p className="text-sm">
                <span className="font-medium">{label(r)}</span>
                <span className="text-muted"> · {r.actor_name ?? t('history.someone')} · <time dateTime={r.at}>{when.format(new Date(r.at))}</time></span>
              </p>
              {r.fields.length > 0 ? <p className="text-xs text-muted">{t('history.fields', { fields: r.fields.join(', ') })}</p> : null}
              {r.note && r.event !== 'stage' ? <p className="text-sm"><span className="text-muted">{t('history.note')}: </span>{r.note}</p> : null}
            </li>
          ))}
        </ol>
      )}
    </section>
  );
}
