import { formatDate, formatNumber, type Locale } from '@serp/i18n';
import type { OfficeRow, PublicLot } from '@serp/db';
import { Icon, type IconName } from '@/components/icon';
import { pick } from '@/lib/content';
import { sitePath } from '@/lib/site-routing';
import { texts } from '@/server/i18n';
import { href, type SiteContext } from '@/server/site';
import { districtName, helplineOf } from './chrome';

/**
 * "For buyers" lots (ADR-19), server components only (no script, JS budget unchanged). Every field shown comes from the
 * public projection (public_site.buyer_lots): item, stage, quantity (a range while expected, exact tonnes in stock), months,
 * quality, certifications, packing and the location at the district's reveal level. Never a producer, mandal or village.
 */
type Stage = 'stock' | 'expected' | 'service';
const stageOf = (l: PublicLot): Stage => (l.kind === 'service' ? 'service' : l.stage === 'stock' ? 'stock' : 'expected');
const STAGE_ICON: Record<Stage, IconName> = { stock: 'package', expected: 'calendar', service: 'briefcase' };

export const lotPage = (code: string) => `for-buyers/${encodeURIComponent(code)}`;
/** The lot page in the site's link mode (host or path), like href() for the fixed pages. */
export const lotHref = (ctx: SiteContext, code: string) => sitePath(ctx.base, ctx.locale, lotPage(code));

const tn = (locale: Locale, v: number) => formatNumber(v, locale, { maximumFractionDigits: 2 });

export function monthLabels(locale: Locale, months: readonly number[], style: 'short' | 'long' = 'short'): string[] {
  const fmt = new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { month: style, timeZone: 'UTC' });
  return [...months].sort((a, b) => a - b).map((m) => fmt.format(new Date(Date.UTC(2024, m - 1, 1))));
}

export async function lotTexts(ctx: SiteContext, l: PublicLot) {
  const b = await texts(ctx.locale, 'site.buyers');
  const per = l.qty_per === 'week' ? ` ${b.t('qtyPerWeek')}` : l.qty_per === 'month' ? ` ${b.t('qtyPerMonth')}` : '';
  const quantity = l.kind === 'service'
    ? (l.capacity_text ?? '—')
    : l.stage === 'stock' && l.qty_t !== null
      ? b.t('qtyExact', { qty: tn(ctx.locale, l.qty_t) }) + per
      : l.qty_low_t !== null && l.qty_high_t !== null
        ? b.t('qtyRange', { low: tn(ctx.locale, l.qty_low_t), high: tn(ctx.locale, l.qty_high_t) }) + per : '—';
  const where = l.location_level === 'district'
    ? b.t('inDistrict', { district: pick(ctx.locale, l.location_name_en ?? ctx.site.name_en, l.location_name_te ?? ctx.site.name_te) })
    : b.t('inState');
  const stage = stageOf(l);
  return {
    b,
    stage,
    stageLabel: b.t(stage === 'stock' ? 'stageStock' : stage === 'expected' ? 'stageExpected' : 'stageService'),
    name: pick(ctx.locale, l.commodity_name_en, l.commodity_name_te),
    quantity,
    window: `${monthLabels(ctx.locale, l.months).join(', ')} ${l.season_year}`,
    where,
    checked: l.checked_on ? b.t('cardChecked', { date: formatDate(`${l.checked_on}T12:00:00+05:30`, ctx.locale) }) : null,
  };
}

/** One lot card (approved design .byr-lot): the whole card is the link to the lot page. */
export async function LotCard({ ctx, lot }: { ctx: SiteContext; lot: PublicLot }) {
  const x = await lotTexts(ctx, lot);
  return (
    <article className={`byr-lot byr-${x.stage}`} data-lot={lot.code}>
      <div className="byr-lot-top">
        <span className="byr-code">{lot.code}</span>
        <span className={`byr-stage byr-st-${x.stage}`}><Icon name={STAGE_ICON[x.stage]} size={14} />{x.stageLabel}</span>
      </div>
      <h3 className="byr-t"><a href={lotHref(ctx, lot.code)}>{x.name}</a></h3>
      {lot.variety ? <p className="byr-v">{lot.variety}</p> : null}
      <dl className="byr-dl">
        <div className="byr-wide"><dt>{x.b.t('lotQuantity')}</dt><dd className="byr-qty">{x.quantity}</dd></div>
        <div><dt>{x.b.t('cardWindow')}</dt><dd>{x.window}</dd></div>
        {lot.grade ? <div><dt>{x.b.t('cardQuality')}</dt><dd>{lot.grade}</dd></div> : null}
        {lot.packing ? <div><dt>{x.b.t('cardPacking')}</dt><dd>{lot.packing}</dd></div> : null}
        <div><dt>{x.b.t('cardWhere')}</dt><dd>{x.where}</dd></div>
      </dl>
      {lot.certifications.length ? (
        <p className="byr-tags"><span className="sr-only">{x.b.t('cardCerts')}: </span>{lot.certifications.map((c) => <span key={c}>{c}</span>)}</p>
      ) : null}
      <span className="byr-go" aria-hidden="true">{x.b.t('viewLot', { code: lot.code })} <Icon name="arrowRight" size={18} /></span>
    </article>
  );
}

/** Supply calendar: the next 12 months (IST), one row per produce or product lot (approved design .byr-cal). */
export async function SupplyCalendar({ ctx, lots, today }: { ctx: SiteContext; lots: PublicLot[]; today: string }) {
  const b = await texts(ctx.locale, 'site.buyers');
  const goods = lots.filter((l) => l.kind !== 'service');
  if (goods.length === 0) return null;
  const year = Number(today.slice(0, 4));
  const month = Number(today.slice(5, 7)) - 1;
  const cols = Array.from({ length: 12 }, (_, k) => ({ m: ((month + k) % 12) + 1, y: year + Math.floor((month + k) / 12) }));
  const short = new Intl.DateTimeFormat(ctx.locale === 'te' ? 'te-IN' : 'en-IN', { month: 'short', timeZone: 'UTC' });
  const long = new Intl.DateTimeFormat(ctx.locale === 'te' ? 'te-IN' : 'en-IN', { month: 'long', year: 'numeric', timeZone: 'UTC' });
  return (
    <section className="byr-cal" aria-labelledby="bcal-h">
      <h2 id="bcal-h" className="byr-cal-h"><Icon name="calendar" size={18} />{b.t('calendarTitle')}</h2>
      <div className="byr-cal-scroll" tabIndex={0} role="region" aria-label={b.t('calendarTitle')}>
        <table>
          <caption className="sr-only">{b.t('calendarCaption')}</caption>
          <thead>
            <tr>
              <th scope="col">{b.t('calendarLot')}</th>
              {cols.map((c, k) => (
                <th scope="col" key={`${c.y}-${c.m}`}>
                  <abbr title={long.format(new Date(Date.UTC(c.y, c.m - 1, 1)))}>{short.format(new Date(Date.UTC(c.y, c.m - 1, 1)))}</abbr>
                  {k === 0 || c.m === 1 ? <small>{c.y}</small> : null}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {goods.map((l) => (
              <tr key={l.code}>
                <th scope="row">
                  <a href={lotHref(ctx, l.code)}>{pick(ctx.locale, l.commodity_name_en, l.commodity_name_te)}</a>
                  <small>{l.code}</small>
                </th>
                {cols.map((c) => (l.months.includes(c.m)
                  ? <td key={c.m} className={l.stage === 'stock' ? 'byr-c-stock' : 'byr-c-exp'}><span className="sr-only">{b.t('calendarAvailable')}</span></td>
                  : <td key={c.m} />))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <p className="byr-legend">
        <span><i className="byr-c-stock" aria-hidden="true" />{b.t('stageStock')}</span>
        <span><i className="byr-c-exp" aria-hidden="true" />{b.t('stageExpected')}</span>
      </p>
    </section>
  );
}

/**
 * How to reach the DRDA about a lot (CLAUDE.md principle 10: no enquiry form, OPEN_DECISIONS #141): the helpline and the
 * published DRDA office e-mail from the site settings and offices, and the contact page.
 */
export async function ContactDrda({ ctx, offices, lotCode }: { ctx: SiteContext; offices: OfficeRow[]; lotCode?: string }) {
  const b = await texts(ctx.locale, 'site.buyers');
  const tel = helplineOf(ctx);
  const email = offices.find((o) => o.kind === 'drda' && o.email)?.email ?? null;
  return (
    <div className="place-card" data-testid="buyer-contact">
      <span className="ic-tile"><Icon name="headset" size={26} /></span>
      <div>
        <h3>{b.t('contactTitle')}</h3>
        <p>{lotCode ? b.t('contactBody', { code: lotCode }) : b.t('contactBodyHub')}</p>
        <ul className="plain" style={{ display: 'grid', gap: 6, margin: '10px 0 0', padding: 0, listStyle: 'none' }}>
          {tel ? <li><Icon name="phone" size={16} /> {b.t('contactHelpline')}: <a href={`tel:${tel}`}>{tel}</a></li> : null}
          {email ? <li><Icon name="mail" size={16} /> {b.t('contactEmail')}: <a href={`mailto:${email}`}>{email}</a></li> : null}
        </ul>
      </div>
      <a className="btn btn-outline" href={href(ctx, 'contact')}>{b.t('contactPage')} <Icon name="arrowRight" size={18} /></a>
    </div>
  );
}

export const districtLabel = (ctx: SiteContext) => districtName(ctx);
