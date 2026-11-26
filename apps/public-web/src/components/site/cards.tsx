import { formatDate, formatNumber } from '@serp/i18n';
import type { FigureRow, PageListRow, PersonRow, PostRow } from '@serp/db';
import { Art, type ArtName } from '@/components/art';
import { Icon, type IconName } from '@/components/icon';
import { cx } from '@/lib/cx';
import { daysBetween, glanceFacts, leaderCards, pick, storageUrl, fileSize, type Category } from '@/lib/content';
import { storageOrigin } from '@/server/backend';
import { texts } from '@/server/i18n';
import { href, type SiteContext } from '@/server/site';
import { Badge, Eyebrow, TeLine } from './bits';

/** How a scheme category is drawn (illustration-kit stop and card tone): configuration of the approved design. */
export const CATEGORY_LOOK: Record<Category, { art: ArtName; tone: string; icon: IconName }> = {
  loan: { art: 'st5', tone: 'mango', icon: 'bank' },
  business: { art: 'st6', tone: 'terra', icon: 'store' },
  skill: { art: 'st4', tone: 'plum', icon: 'cap' },
  farm: { art: 'st9', tone: 'leaf', icon: 'sprout' },
  machinery: { art: 'st8', tone: 'river', icon: 'tractor' },
  benefit: { art: 'st1', tone: 'terra', icon: 'handHeart' },
};
const DEFAULT_LOOK = { art: 'st2' as ArtName, tone: 'leaf', icon: 'layers' as IconName };
export const lookOf = (category: string | null) => (category && category in CATEGORY_LOOK ? CATEGORY_LOOK[category as Category] : DEFAULT_LOOK);

export async function SchemeCard({ ctx, scheme }: { ctx: SiteContext; scheme: PageListRow }) {
  const [s, cat, aud] = await Promise.all([texts(ctx.locale, 'site.schemes'), texts(ctx.locale, 'site.cat'), texts(ctx.locale, 'site.aud')]);
  const look = lookOf(scheme.category);
  const title = pick(ctx.locale, scheme.title_en, scheme.title_te);
  const teTitle = ctx.locale === 'en' && scheme.title_te ? scheme.title_te : undefined;
  const who = scheme.audiences.length === 0 ? s.t('everyone') : scheme.audiences.map((a) => (aud.has(a) ? aud.t(a) : a)).join(', ');
  return (
    <article className={`scheme-card tone-${look.tone}`} id={`sc-${scheme.slug}`}>
      <div className="sc-art" aria-hidden="true"><span className="sc-disc" /><Art name={look.art} /></div>
      <div className="sc-body">
        {scheme.category && cat.has(scheme.category) ? <p className="sc-cat"><Icon name={look.icon} size={16} />{cat.t(scheme.category)}</p> : null}
        <h3 className="sc-title"><a href={href(ctx, 'schemes') + `/${scheme.slug}`}>{title}</a></h3>
        <TeLine te={teTitle} className="sc-te" />
        {pick(ctx.locale, scheme.summary_en, scheme.summary_te) ? <p className="sc-d">{pick(ctx.locale, scheme.summary_en, scheme.summary_te)}</p> : null}
        <p className="sc-who"><Icon name="users" size={16} /><span>{s.t('for')}: {who}</span></p>
        <span className="sc-link" aria-hidden="true">{s.t('detailsLink')} <Icon name="arrowRight" size={18} /></span>
      </div>
    </article>
  );
}

const KIND_ICON = { announcement: 'megaphone', tender: 'tender', news: 'news', event: 'calendar', story: 'quote' } as const;

export async function NoticeItem({ ctx, post, today }: { ctx: SiteContext; post: PostRow; today: string }) {
  const [u, cm] = await Promise.all([texts(ctx.locale, 'site.updates'), texts(ctx.locale, 'site.common')]);
  const day = post.issued_on ?? post.published_at?.slice(0, 10) ?? today;
  const d = new Date(`${day}T00:00:00Z`);
  const left = post.last_date ? daysBetween(today, post.last_date) : null;
  const title = pick(ctx.locale, post.title_en, post.title_te);
  const pdf = storageUrl(storageOrigin(), post.document_bucket, post.document_path);
  const size = fileSize(post.document_bytes, ctx.locale);
  return (
    <li className="notice">
      <p className="n-date" aria-hidden="true">
        <span className="d">{d.getUTCDate()}</span>
        <span className="m">{new Intl.DateTimeFormat(ctx.locale === 'te' ? 'te-IN' : 'en-IN', { month: 'short', timeZone: 'UTC' }).format(d)}</span>
      </p>
      <div className="n-body">
        <p className="n-meta"><span>{u.t(`kind1.${post.kind}`)}</span><span className={cx('sep')} aria-hidden="true">·</span><time dateTime={day}>{formatDate(day, ctx.locale)}</time></p>
        <h3 className="n-t">{title}</h3>
        <div className="n-tags">
          {pdf ? <span className="badge-pdf"><Icon name="file" size={14} />{cm.t('pdf')}{size ? ` · ${size}` : ''}</span> : null}
          {post.last_date ? (
            <span className="chip-last"><Icon name="calendar" size={14} />
              {post.is_open ? cm.t('lastDate', { date: formatDate(post.last_date, ctx.locale) }) : cm.t('closed', { date: formatDate(post.last_date, ctx.locale) })}
            </span>
          ) : null}
          {left !== null && left >= 0 && left <= 7 ? <span className="chip-soon">{cm.t('daysLeft', { count: left })}</span> : null}
          {pick(ctx.locale, post.place_en, post.place_te) ? <span className="chip-place"><Icon name="pin" size={14} />{pick(ctx.locale, post.place_en, post.place_te)}</span> : null}
          {post.reference_no ? <span className="chip-ref">{post.reference_no}</span> : null}
        </div>
      </div>
      {pdf ? (
        <a className="n-dl" href={pdf} target="_blank" rel="noopener noreferrer" aria-label={u.t('download', { title })}><Icon name="download" size={20} /></a>
      ) : <span className="n-go" aria-hidden="true"><Icon name={KIND_ICON[post.kind]} size={20} /></span>}
    </li>
  );
}

export async function Glance({ ctx, figures, variant }: { ctx: SiteContext; figures: FigureRow[]; variant: 'band' | 'row' }) {
  const [fx, cm] = await Promise.all([texts(ctx.locale, 'site.facts'), texts(ctx.locale, 'site.common')]);
  const facts = glanceFacts(ctx.site, figures, ctx.locale);
  const value = (v: number | null) => (v === null ? '—' : formatNumber(v, ctx.locale));
  const tag = (f: (typeof facts)[number]) => (f.source === 'lgd' ? fx.t('lgd') : f.source === 'published' ? fx.t('published') : cm.t('drdaToConfirm'));
  const snap = ctx.site.lgd.snapshot;
  const sources = (
    <>
      <strong>{cm.t('sources')}.</strong>{' '}
      {snap ? cm.t('lgdSource', { source: snap.source, date: formatDate(snap.extracted_at, ctx.locale) }) : null}{' '}
      {facts.filter((f) => f.source === 'published').map((f) => `${fx.t(f.key)}: ${cm.t('figureSource', { note: f.note ?? '', date: f.asOf ? formatDate(f.asOf, ctx.locale) : '' })} `)}
      {facts.some((f) => f.source === 'pending' && f.key !== 'mandals' && f.key !== 'villages') ? cm.t('figuresPending') : null}
    </>
  );
  if (variant === 'row') {
    return (
      <>
        <dl className="fact-row">
          {facts.map((f) => (
            <div className="fact" key={f.key}>
              <dd>{value(f.value)}</dd>
              <dt>{fx.t(f.key)}<TeLine te={fx.te(f.key)} as="span" className="te" /></dt>
              <dd className="tag">{tag(f)}</dd>
            </div>
          ))}
        </dl>
        <p className="src-note"><Icon name="info" size={16} /><span>{sources}</span></p>
      </>
    );
  }
  return (
    <>
      <dl className="gl-facts">
        {facts.map((f) => (
          <div className="gl-fact" key={f.key}>
            <dt><span>{fx.t(f.key)}</span><TeLine te={fx.te(f.key)} as="span" className="te" /></dt>
            <dd>{value(f.value)}</dd>
            <dd className="gl-src-tag">{tag(f)}</dd>
          </div>
        ))}
      </dl>
      <p className="gl-src"><Icon name="info" size={16} /><span>{sources}</span></p>
    </>
  );
}

export async function LeaderGrid({ ctx, people }: { ctx: SiteContext; people: PersonRow[] }) {
  const l = await texts(ctx.locale, 'site.leaders');
  const cards = leaderCards(people);
  const origin = storageOrigin();
  if (cards.kind === 'published') {
    return (
      <ul className="leader-grid" tabIndex={0} aria-label={(await texts(ctx.locale, 'site.home')).t('leadersTitle')}>
        {cards.people.map((p, i) => {
          const photo = storageUrl(origin, p.photo_bucket, p.photo_path);
          const name = pick(ctx.locale, p.name_en, p.name_te);
          return (
            <li className="leader" key={p.id}>
              <div className="ld-photo">
                {photo
                  ? <img src={photo} alt={pick(ctx.locale, p.photo_alt_en, p.photo_alt_te) || name} width={p.photo_width ?? 200} height={p.photo_height ?? 240} loading="lazy" />
                  : <><Art name={`portrait-${((i % 5) + 1) as 1 | 2 | 3 | 4 | 5}`} className="art" /><span className="ph-chip"><Icon name="camera" size={14} />{l.t('photo')}</span></>}
              </div>
              <h3 className="ld-name">{name || l.t('namePending')}</h3>
              <p className="ld-role">{pick(ctx.locale, p.designation_en, p.designation_te)}</p>
              <p className="ld-org">{pick(ctx.locale, p.organisation_en, p.organisation_te)}</p>
            </li>
          );
        })}
      </ul>
    );
  }
  return (
    <ul className="leader-grid" tabIndex={0} aria-label={(await texts(ctx.locale, 'site.home')).t('leadersTitle')}>
      {cards.slots.map((slot, i) => (
        <li className="leader" key={slot}>
          <div className="ld-photo"><Art name={`portrait-${(i + 1) as 1 | 2 | 3 | 4 | 5}`} className="art" /><span className="ph-chip"><Icon name="camera" size={14} />{l.t('photo')}</span></div>
          <h3 className="ld-name">{l.t(slot)}</h3>
          <p className="ld-role"><Badge>{l.t('namePending')}</Badge></p>
          <p className="ld-org">{l.t(`${slot}Org`)}</p>
        </li>
      ))}
    </ul>
  );
}

export { Eyebrow };
