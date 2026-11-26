import type { Metadata } from 'next';
import { setRequestLocale } from 'next-intl/server';
import { isLocale } from '@serp/i18n';
import { notFound } from 'next/navigation';
import { Art } from '@/components/art';
import { Icon, type IconName } from '@/components/icon';
import { JsonLd } from '@/components/json-ld';
import { Badge, Empty, Eyebrow, More, SecHead, TeLine } from '@/components/site/bits';
import { Glance, LeaderGrid, NoticeItem, SchemeCard } from '@/components/site/cards';
import { districtName, helplineOf, SiteShell } from '@/components/site/chrome';
import { Directory } from '@/components/site/directory';
import { Journey } from '@/components/site/journey';
import { cx } from '@/lib/cx';
import { groupPosts, pick, storageUrl, todayIST } from '@/lib/content';
import type { SitePage } from '@/lib/site-routing';
import { storageOrigin } from '@/server/backend';
import { loadFigures, loadMedia, loadPages, loadPeople, loadPosts } from '@/server/data';
import { texts } from '@/server/i18n';
import { organisationLd, pageMetadata } from '@/server/meta';
import { getContext, href, type SiteContext } from '@/server/site';

export const revalidate = 300;

type Params = { params: Promise<{ locale: string; site: string }> };

export async function generateMetadata({ params }: Params): Promise<Metadata> {
  const { locale, site } = await params;
  const ctx = await getContext(locale, site);
  if (ctx.kind === 'directory') return {};
  return pageMetadata(ctx, 'home', null);
}

export default async function HomePage({ params }: Params) {
  const { locale, site } = await params;
  if (!isLocale(locale)) notFound();
  setRequestLocale(locale);
  const ctx = await getContext(locale, site);
  if (ctx.kind === 'directory') return <Directory ctx={ctx} />;
  return <Home ctx={ctx} />;
}

const TASKS: { key: string; icon: IconName; tone: string; to: [SitePage, string?] }[] = [
  { key: 'findScheme', icon: 'search', tone: 'leaf', to: ['schemes'] },
  { key: 'eligible', icon: 'checkCircle', tone: 'mango', to: ['schemes', 'ps-finder'] },
  { key: 'business', icon: 'briefcase', tone: 'terra', to: ['start-a-business'] },
  { key: 'machinery', icon: 'tractor', tone: 'river', to: ['livelihoods', 'ps-chc'] },
  { key: 'tenders', icon: 'tender', tone: 'plum', to: ['updates', 'tender'] },
  { key: 'contact', icon: 'phone', tone: 'forest', to: ['contact'] },
];

const LIVE = [
  { k: 'fpo', n: '01', flow: ['users', 'package', 'store'] as IconName[], to: 'ps-fpo' },
  { k: 'chc', n: '02', flow: ['tractor', 'checkCircle', 'store'] as IconName[], to: 'ps-chc' },
  { k: 'ifc', n: '03', flow: ['wheat', 'cow', 'leaf'] as IconName[], to: 'ps-ifc' },
] as const;

async function Home({ ctx }: { ctx: SiteContext }) {
  const { locale } = ctx;
  const code = ctx.site.code;
  const [h, lv, cm, u, sc, ch] = await Promise.all([
    texts(locale, 'site.home'), texts(locale, 'site.live'), texts(locale, 'site.common'), texts(locale, 'site.updates'),
    texts(locale, 'site.schemes'), texts(locale, 'site.chrome'),
  ]);
  const [posts, schemes, people, figures, slides] = await Promise.all([
    loadPosts(code), loadPages(code, 'scheme'), loadPeople(code), loadFigures(code), loadMedia(code, 'hero_slide'),
  ]);
  const today = todayIST();
  const groups = groupPosts(posts, today);
  const notices = groups.open.filter((p) => p.kind !== 'story').slice(0, 6);
  const news = groups.byKind.news.slice(0, 3);
  const district = districtName(ctx);
  const tel = helplineOf(ctx);
  const L = (p: SitePage, hash?: string) => href(ctx, p, hash);
  const slide = slides.find((s) => s.kind === 'image');
  const slideUrl = slide ? storageUrl(storageOrigin(), slide.storage_bucket, slide.storage_path) : null;

  return (
    <SiteShell ctx={ctx} page="home">
      <JsonLd data={await organisationLd(ctx)} />
      <section className={cx('hero')} aria-labelledby="hero-h">
        <Art name="hills-light" className="hills" eager />
        <div className="wrap hero-in">
          <div className="hero-text">
            <p className="hero-kicker"><span className="kdot" aria-hidden="true" />{h.t('kicker')}</p>
            <h1 id="hero-h" tabIndex={-1}>{h.t('h1')}</h1>
            <TeLine te={h.te('h1')} className="hero-te" />
            <p className="hero-lead">{h.t('lead')}</p>
            <div className="hero-cta">
              <a className={cx('btn btn-mango btn-lg')} href={L('schemes')}>{h.t('findScheme')}<Icon name="arrowRight" size={20} /></a>
              <a className={cx('btn btn-ghost btn-lg')} href="#ps-journey">{h.t('seeSteps')}<Icon name="arrowDown" size={20} /></a>
            </div>
            {tel ? <p className="hero-help"><Icon name="headset" size={18} /><span>{h.t('heroHelp', { number: tel })}</span></p> : null}
          </div>
          <div className="hero-media">
            <div className="slides is-paused">
              <div className="sl-track">
                <figure className="slide is-active">
                  {slide && slideUrl ? (
                    <img className="art" src={slideUrl} alt={pick(locale, slide.alt_en, slide.alt_te)} width={slide.width ?? 1000} height={slide.height ?? 800} />
                  ) : (
                    <>
                      <Art name="slide-dawn" className="art" eager />
                      <span className="ph-label"><Icon name="camera" size={16} />{cm.t('photoPending')}</span>
                    </>
                  )}
                  <figcaption>
                    <span className="cap-t">{slide ? pick(locale, slide.caption_en, slide.caption_te) : h.t('slideCaption')}</span>
                    {slide?.credit ? <span className="cap-m">{slide.credit}</span> : null}
                  </figcaption>
                </figure>
              </div>
            </div>
          </div>
        </div>
      </section>

      <section className="tasks" aria-labelledby="tasks-h">
        <div className="wrap">
          <div className="tasks-card">
            <h2 id="tasks-h" className="tasks-h">{h.t('tasksTitle')} <TeLine te={h.te('tasksTitle')} as="span" className="te" /></h2>
            <ul className={cx('task-grid')}>
              {TASKS.map((x) => (
                <li key={x.key}>
                  <a className={`task tone-${x.tone}`} href={L(x.to[0], x.to[1])}>
                    <span className="task-ic"><Icon name={x.icon} size={24} /></span>
                    <span className="task-t">{h.t(`tasks.${x.key}`)}</span>
                    <TeLine te={h.te(`tasks.${x.key}`)} as="span" className="task-te" />
                    <span className="task-d">{h.t(`tasks.${x.key}D`)}</span>
                    <span className="task-go" aria-hidden="true"><Icon name="arrowRight" size={18} /></span>
                  </a>
                </li>
              ))}
            </ul>
          </div>
        </div>
      </section>

      <section className="byr-band" aria-labelledby="byb-h">
        <div className="wrap">
          <div className="byr-band-in">
            <span className="byr-band-ic" aria-hidden="true"><Icon name="package" size={30} /></span>
            <div className="byr-band-tx">
              <Eyebrow icon="handHeart">{ch.t('forBuyers')}</Eyebrow>
              <h2 id="byb-h">{h.t('buyBandTitle')}</h2>
              <p>{h.t('buyBandBody')}</p>
            </div>
            <a className={cx('btn btn-mango btn-lg')} href={L('for-buyers')}>{h.t('buyBandCta')} <Icon name="arrowRight" size={18} /></a>
          </div>
        </div>
      </section>

      <Journey ctx={ctx} />

      <section className="section sch-home" aria-labelledby="sch-h">
        <div className="wrap">
          <SecHead id="sch-h" eyebrow={{ icon: 'layers', text: h.t('schemesEyebrow') }} title={h.t('schemesTitle')} te={h.te('schemesTitle')}
            lead={h.t('schemesLead')} link={{ href: L('schemes'), label: h.t('schemesAll') }} />
          {schemes.length > 0 ? (
            <ul className="scheme-grid">{schemes.slice(0, 6).map((s) => <li key={s.id}><SchemeCard ctx={ctx} scheme={s} /></li>)}</ul>
          ) : (
            <Empty icon="layers" title={sc.t('emptyTitle')}
              links={<>{tel ? <More href={`tel:${tel}`}>{ch.t('call', { number: tel })}</More> : null}<More href={L('contact')}>{sc.t('emptyContact')}</More></>}>
              {sc.t('emptyBody', { district })}
            </Empty>
          )}
        </div>
      </section>

      <section className="section sec-alt upd-home" aria-labelledby="up-h">
        <div className="wrap">
          <SecHead id="up-h" eyebrow={{ icon: 'megaphone', text: h.t('updatesEyebrow') }} title={h.t('updatesTitle')} te={h.te('updatesTitle')}
            link={{ href: L('updates'), label: h.t('updatesAll') }} />
          <div className="upd-grid">
            <div>
              {notices.length > 0 ? (
                <ul className="notice-list">{notices.map((p) => <NoticeItem key={p.id} ctx={ctx} post={p} today={today} />)}</ul>
              ) : (
                <Empty icon="megaphone" title={cm.t('nothingYet')}>{u.t('lead')}</Empty>
              )}
            </div>
            <aside className="closing" aria-labelledby="cl-h">
              <h3 id="cl-h"><Icon name="clock" size={18} />{h.t('closingSoon')}</h3>
              {groups.closingSoon.length > 0 ? (
                <ol>
                  {groups.closingSoon.map((p) => (
                    <li key={p.id}>
                      <a href={L('updates', p.kind)}>
                        <span className="cl-t">{pick(locale, p.title_en, p.title_te)}</span>
                        <span className="cl-m">{u.t(`kind1.${p.kind}`)}</span>
                      </a>
                    </li>
                  ))}
                </ol>
              ) : <p className="cl-note">{h.t('nothingClosing')}</p>}
            </aside>
          </div>
        </div>
      </section>

      <section className="section live" aria-labelledby="lv-h">
        <div className="wrap">
          <SecHead id="lv-h" eyebrow={{ icon: 'sprout', text: h.t('livelihoodsEyebrow') }} title={h.t('livelihoodsTitle')} te={h.te('livelihoodsTitle')}
            lead={h.t('livelihoodsLead')} link={{ href: L('livelihoods'), label: h.t('livelihoodsAll') }} />
          <div className="live-grid">
            {LIVE.map((c) => (
              <article className={`live-card lc-${c.k}`} key={c.k}>
                <div className="lc-art" aria-hidden="true"><Art name={`vg-${c.k}`} className="vg" /></div>
                <p className="lc-k">{c.n}</p>
                <h3>{lv.t(c.k)}</h3>
                <TeLine te={lv.te(c.k)} className="te lc-te" />
                <p>{lv.t(`${c.k}Body`)}</p>
                <ol className="flow">
                  {c.flow.map((icon, i) => <li key={icon}><span className="fl-ic"><Icon name={icon} size={20} /></span><span className="fl-l">{lv.t(`${c.k}Flow${i + 1}`)}</span></li>)}
                </ol>
                <More href={L('livelihoods', c.to)}>{lv.t(`${c.k}More`)}</More>
              </article>
            ))}
          </div>
        </div>
      </section>

      <section className="glance" aria-labelledby="gl-h">
        <Art name="hills-light" className="hills" />
        <div className="wrap gl-in">
          <div className="gl-text">
            <Eyebrow icon="map" light>{h.t('glanceEyebrow')}</Eyebrow>
            <h2 id="gl-h">{district}</h2>
            <TeLine te={h.te('glanceEyebrow')} className="gl-te" />
            <p className="gl-lead">{h.t('glanceLead')}</p>
          </div>
          <Glance ctx={ctx} figures={figures} variant="band" />
        </div>
      </section>

      <section className="section leaders" aria-labelledby="ld-h">
        <div className="wrap">
          <SecHead id="ld-h" eyebrow={{ icon: 'users', text: h.t('leadersEyebrow') }} title={h.t('leadersTitle')} te={h.te('leadersTitle')}
            link={{ href: L('about', 'ps-whos-who'), label: h.t('leadersLink') }} />
          <LeaderGrid ctx={ctx} people={people} />
          <p className="note-line"><Icon name="info" size={16} />{h.t('leadersNote')}</p>
        </div>
      </section>

      <section className="section sec-alt news" aria-labelledby="nw-h">
        <div className="wrap">
          <SecHead id="nw-h" eyebrow={{ icon: 'news', text: h.t('newsEyebrow') }} title={h.t('newsTitle')} te={h.te('newsTitle')}
            link={{ href: L('updates', 'news'), label: h.t('newsAll') }} />
          {news.length > 0 ? (
            <ul className="news-grid">
              {news.map((p, i) => (
                <li key={p.id}>
                  <article className="news-card">
                    <div className="nc-media"><Art name={(['slide-market', 'slide-dusk', 'slide-river'] as const)[i % 3] ?? 'slide-market'} className="art" /><span className="ph-label"><Icon name="camera" size={14} />{cm.t('photoPending')}</span></div>
                    <div className="nc-body">
                      <p className="nc-meta"><span className="nc-tag">{u.t('kind1.news')}</span>{p.issued_on ? <time dateTime={p.issued_on}>{p.issued_on}</time> : null}</p>
                      <h3 className="nc-t"><a href={L('updates', 'news')}>{pick(locale, p.title_en, p.title_te)}</a></h3>
                      {pick(locale, p.summary_en, p.summary_te) ? <p className="nc-x">{pick(locale, p.summary_en, p.summary_te)}</p> : null}
                    </div>
                  </article>
                </li>
              ))}
            </ul>
          ) : <Empty icon="news" title={cm.t('nothingYet')}>{u.t('storiesEmptyBody')}</Empty>}
          <div className="media-row">
            <h3 className="media-h">{h.t('mediaTitle')} <TeLine te={h.te('mediaTitle')} as="span" className="te" /></h3>
            <ul className="media-grid">
              {([['megaphone', 'news', L('updates', 'news')], ['book', 'notices', L('updates', 'announcement')], ['quote', 'stories', L('updates', 'ps-stories')], ['package', 'buyers', L('for-buyers')]] as const).map(([icon, key, to]) => (
                <li key={key}>
                  <a className="media-tile" href={to}>
                    <span className="mt-ic"><Icon name={icon} size={26} /></span>
                    <span className="mt-t">{h.t(`media.${key}`)}</span>
                    <TeLine te={h.te(`media.${key}`)} as="span" className="mt-te" />
                  </a>
                </li>
              ))}
            </ul>
          </div>
          {news.length === 0 ? null : <p className="note-line"><Badge>{cm.t('photoPending')}</Badge></p>}
        </div>
      </section>
    </SiteShell>
  );
}
