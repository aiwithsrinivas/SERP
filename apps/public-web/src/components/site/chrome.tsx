import type { ReactNode } from 'react';
import { formatDate } from '@serp/i18n';
import { Art } from '@/components/art';
import { Icon, type IconName } from '@/components/icon';
import { cx } from '@/lib/cx';
import { pick } from '@/lib/content';
import { sitePath, type SitePage } from '@/lib/site-routing';
import { loadOffices } from '@/server/data';
import { texts } from '@/server/i18n';
import { href, type SiteContext } from '@/server/site';
import { TeLine } from './bits';
import { NavBehaviour, TextSize } from './client';

/** Which main-menu item a page belongs to (PUBLIC_WEBSITE_SITEMAP §1 primary navigation). */
const NAV_OF: Partial<Record<SitePage, NavKey>> = { 'for-buyers': 'livelihoods', products: 'livelihoods' };
type NavKey = 'home' | 'about' | 'schemes' | 'business' | 'livelihoods' | 'projects' | 'updates' | 'contact';
const NAV: { key: NavKey; page: SitePage }[] = [
  { key: 'home', page: 'home' }, { key: 'about', page: 'about' }, { key: 'schemes', page: 'schemes' },
  { key: 'business', page: 'start-a-business' }, { key: 'livelihoods', page: 'livelihoods' }, { key: 'projects', page: 'projects' },
  { key: 'updates', page: 'updates' }, { key: 'contact', page: 'contact' },
];

interface MenuLink { icon: IconName; title: string; desc?: string; href: string }
interface MenuCol { h: string; tone?: 'clay' | 'gold'; items: MenuLink[]; extra?: { tone: 'gold'; items: MenuLink[] } }
interface Menu { wide?: boolean; cols: MenuCol[]; feature?: { title: string; body: string; cta: string; href: string } }

export const helplineOf = (ctx: SiteContext) => ctx.site.helpline ?? null;
export const districtName = (ctx: SiteContext) => pick(ctx.locale, ctx.site.name_en, ctx.site.name_te);

/** Every page of a district site: GIGW strip, header, menus, the page, Need help? and the policy footer. */
export async function SiteShell({ ctx, page, children }: { ctx: SiteContext; page: SitePage; children: ReactNode }) {
  const { locale } = ctx;
  const te = locale === 'te';
  const [c, m, n, f, h, cm, aud, cat, chromeTe] = await Promise.all([
    texts(locale, 'site.chrome'), texts(locale, 'site.menu'), texts(locale, 'site.nav'), texts(locale, 'site.footer'),
    texts(locale, 'site.help'), texts(locale, 'site.common'), texts(locale, 'site.aud'), texts(locale, 'site.cat'),
    texts('te', 'site.chrome'),
  ]);
  const CAT_ICON = { loan: 'bank', business: 'store', skill: 'cap', farm: 'sprout', machinery: 'tractor', benefit: 'handHeart' } as const;
  const offices = await loadOffices(ctx.site.code);
  const drda = offices.find((o) => o.kind === 'drda') ?? null;
  const district = districtName(ctx);
  const tel = helplineOf(ctx);
  const current: NavKey = NAV_OF[page] ?? (NAV.find((x) => x.page === page)?.key as NavKey | undefined) ?? 'home';
  const L = (p: SitePage, hash?: string) => href(ctx, p, hash);
  const other = te ? 'en' : 'te';
  const lastUpdated = ctx.site.last_updated ? formatDate(ctx.site.last_updated, locale) : null;

  const menus: Partial<Record<NavKey, Menu>> = {
    about: { cols: [
      { h: m.t('aboutUs'), items: [
        { icon: 'map', title: m.t('districtProfile'), desc: m.t('districtProfileD', { district }), href: L('about', 'ps-district') },
        { icon: 'building', title: m.t('drdaProfile'), desc: m.t('drdaProfileD'), href: L('about', 'ps-drda') },
        { icon: 'spark', title: m.t('serp'), desc: m.t('serpD'), href: L('about', 'ps-serp') },
      ] },
      { h: m.t('people'), items: [
        { icon: 'users', title: m.t('whosWho'), desc: m.t('whosWhoD'), href: L('about', 'ps-whos-who') },
        { icon: 'briefcase', title: m.t('team'), desc: m.t('teamD'), href: L('about', 'ps-team') },
      ] },
    ] },
    schemes: { wide: true, cols: [
      { h: m.t('byWho'), items: [
        { icon: 'users', title: aud.t('women'), href: L('schemes', 'for-women') },
        { icon: 'millet', title: aud.t('farmers'), href: L('schemes', 'for-farmers') },
        { icon: 'cap', title: aud.t('youth'), href: L('schemes', 'for-youth') },
        { icon: 'store', title: aud.t('entrepreneurs'), href: L('schemes', 'for-entrepreneurs') },
      ], extra: { tone: 'gold', items: [{ icon: 'list', title: m.t('allSchemes'), desc: m.t('allSchemesD'), href: L('schemes', 'ps-list') }] } },
      { h: m.t('byNeed'), tone: 'clay', items: (Object.keys(CAT_ICON) as (keyof typeof CAT_ICON)[]).map((k) => ({
        icon: CAT_ICON[k], title: cat.t(k), href: L('schemes', `cat-${k}`),
      })) },
    ], feature: { title: m.t('featureTitle'), body: m.t('featureBody'), cta: c.t('eligible'), href: L('schemes', 'ps-finder') } },
    business: { cols: [
      { h: m.t('yourPath'), items: [
        { icon: 'route', title: m.t('journey'), desc: m.t('journeyD'), href: L('start-a-business', 'ps-journey') },
        { icon: 'bank', title: m.t('compare'), desc: m.t('compareD'), href: L('start-a-business', 'ps-compare') },
      ] },
      { h: m.t('getHelp'), items: [
        { icon: 'headset', title: m.t('helpAlong'), desc: m.t('helpAlongD'), href: L('start-a-business', 'ps-help') },
        { icon: 'phone', title: f.t('contactUs'), href: L('contact') },
      ] },
    ] },
    livelihoods: { cols: [
      { h: m.t('farm'), items: [
        { icon: 'warehouse', title: m.t('fpo'), desc: m.t('fpoD'), href: L('livelihoods', 'ps-fpo') },
        { icon: 'tractor', title: m.t('chc'), desc: m.t('chcD'), href: L('livelihoods', 'ps-chc') },
        { icon: 'cluster', title: m.t('ifc'), desc: m.t('ifcD'), href: L('livelihoods', 'ps-ifc') },
      ] },
      { h: m.t('buyHire'), tone: 'clay', items: [
        { icon: 'package', title: m.t('buyers'), desc: m.t('buyersD'), href: L('for-buyers') },
        { icon: 'store', title: m.t('products'), desc: m.t('productsD'), href: L('products') },
      ] },
    ] },
    updates: { cols: [
      { h: m.t('notices'), items: [
        { icon: 'megaphone', title: m.t('announcements'), href: L('updates', 'announcement') },
        { icon: 'tender', title: m.t('tenders'), href: L('updates', 'tender') },
        { icon: 'archive', title: m.t('archive'), desc: m.t('archiveD'), href: L('updates', 'ps-archive') },
      ] },
      { h: m.t('media'), items: [
        { icon: 'news', title: m.t('news'), href: L('updates', 'news') },
        { icon: 'calendar', title: m.t('events'), href: L('updates', 'event') },
        { icon: 'quote', title: m.t('stories'), href: L('updates', 'ps-stories') },
      ] },
    ] },
  };

  const link = (it: MenuLink, tone?: string) => (
    <li key={it.href}>
      <a className="mg-link" href={it.href}>
        <span className={cx('mg-ic', tone && `mg-ic-${tone}`)}><Icon name={it.icon} size={20} /></span>
        <span className="mg-tx"><span className="mg-t">{it.title}</span>{it.desc ? <span className="mg-d">{it.desc}</span> : null}</span>
      </a>
    </li>
  );

  return (
    <div id="pd-root" className={cx('pd', `pg-${page}`, te && 'is-te')} lang={locale}>
      <a className="skip" href="#pd-main">{c.t('skip')}</a>
      {ctx.site.status === 'pilot' ? (
        <div className="mock-note" role="note"><div className="wrap"><span>{c.t('pilotNote', { district })}</span></div></div>
      ) : null}

      <div className="gov-strip">
        <div className="wrap gov-in">
          <p className="gov-name">
            <span lang={te ? 'te' : 'en'}>{c.t('govName')}</span>
            <span className={cx('sep')} aria-hidden="true" />
            {te ? <span lang="en">Government of Andhra Pradesh</span> : <TeLine te={c.te('govName')} as="span" className="te" />}
          </p>
          <ul className="gov-tools">
            <li className="hide-md"><a href="#pd-main">{c.t('skip')}</a></li>
            <li className="hide-md"><a href={L('screen-reader-access')}>{c.t('screenReader')}</a></li>
            <li className="hide-sm"><TextSize label={c.t('textSize')} names={[c.t('textSmaller'), c.t('textNormal'), c.t('textLarger')]} /></li>
            <li>
              <div className={cx('seg seg-lang')} role="group" aria-label={c.t('language')}>
                <a href={sitePath(ctx.base, 'te', page)} lang="te" hrefLang="te" aria-current={te ? 'true' : undefined} className="pd-lang">తెలుగు</a>
                <a href={sitePath(ctx.base, 'en', page)} lang="en" hrefLang="en" aria-current={te ? undefined : 'true'} className="pd-lang">English</a>
              </div>
            </li>
            {tel ? (
              <li><a className="helpline" href={`tel:${tel}`}><Icon name="phone" size={16} /><span className="hide-sm">{c.t('helpline')}</span><strong>{tel}</strong></a></li>
            ) : null}
          </ul>
        </div>
      </div>

      <header className="site-header">
        <div className="wrap hdr-in">
          <a className={cx('brand')} href={L('home')}>
            <img className={cx('emblem')} src="/brand/ap-emblem.png" alt={c.t('emblemAlt')} width={68} height={68} decoding="async" />
            <span className={cx('brand-text')}>
              <span className="brand-en">{te ? `డీఆర్‌డీఏ ${district}` : `DRDA ${district}`}</span>
              {te ? <span className="brand-te" lang="en">DRDA {ctx.site.name_en}</span> : <TeLine te={`${c.te('brandSub')} · ${pick('te', ctx.site.name_en, ctx.site.name_te)}`} as="span" className="brand-te te" />}
              <span className="brand-sub">{c.t('brandSub')}</span>
            </span>
          </a>
          <a className="serp" href="https://serp.ap.gov.in" target="_blank" rel="noopener noreferrer">
            <span className="serp-text">
              <span className="serp-k">{c.t('serpKicker')}</span>
              <span className="serp-n">{c.t('serpName')}</span>
              <span className="serp-d">{c.t('serpFull')}</span>
            </span>
            <img src="/brand/serp-logo.png" alt={c.t('serpLogoAlt')} width={58} height={58} decoding="async" />
            <span className={cx('sr-only')}> ({c.t('opensNewTab')})</span>
          </a>
        </div>
      </header>

      <div className="m-bar">
        <div className="wrap m-bar-in">
          <button className="m-btn m-menu" type="button" aria-expanded="false" aria-controls="site-nav" data-pd-menu="">
            <Icon name="menu" size={20} /><span>{c.t('menu')}</span>
          </button>
          <a className="m-btn" href={L('for-buyers')} aria-current={page === 'for-buyers' ? 'page' : undefined}><Icon name="package" size={18} /><span>{c.t('forBuyers')}</span></a>
        </div>
      </div>
      <nav className="site-nav" id="site-nav" aria-label={c.t('mainNav')}>
        <div className="wrap nav-in">
          <ul className="nav-list">
            {NAV.map(({ key, page: p }) => {
              const on = key === current;
              const menu = menus[key];
              const label = n.t(key);
              if (!menu) {
                return (
                  <li key={key} className={cx('nav-item', on && 'is-current')}>
                    <a className="nav-link" href={L(p)} aria-current={on ? 'page' : undefined}>{label}</a>
                  </li>
                );
              }
              return (
                <li key={key} className={cx('nav-item has-menu', on && 'is-current')}>
                  <a className="nav-link" href={L(p)} aria-current={on ? 'page' : undefined}>{label}</a>
                  <button className="nav-caret" type="button" aria-expanded="false" aria-controls={`mg-${key}`}>
                    <span className={cx('sr-only')}>{c.t('menuOf', { item: label })}</span><Icon name="chevDown" size={16} />
                  </button>
                  <div className={cx('mega', menu.wide && 'mega-wide')} id={`mg-${key}`} role="region" aria-label={c.t('menuOf', { item: label })}>
                    <div className="mg-in">
                      {menu.cols.map((col) => (
                        <div className="mg-col" key={col.h}>
                          <p className="mg-h">{col.h}</p>
                          <ul>{col.items.map((it) => link(it, col.tone))}</ul>
                          {col.extra ? <ul className="mg-extra">{col.extra.items.map((it) => link(it, col.extra?.tone))}</ul> : null}
                        </div>
                      ))}
                      {menu.feature ? (
                        <div className="mg-feature">
                          <span className="mg-f-ic" aria-hidden="true"><Icon name="checkCircle" size={22} /></span>
                          <p className="mg-f-t">{menu.feature.title}</p>
                          <p className="mg-f-d">{menu.feature.body}</p>
                          <a className="mg-f-btn" href={menu.feature.href}>{menu.feature.cta} <Icon name="arrowRight" size={16} /></a>
                        </div>
                      ) : null}
                    </div>
                  </div>
                </li>
              );
            })}
          </ul>
          <a className="nav-cta" href={L('for-buyers')} aria-current={page === 'for-buyers' ? 'page' : undefined}><Icon name="package" size={18} />{c.t('forBuyers')}</a>
        </div>
      </nav>

      <main id="pd-main" tabIndex={-1}>{children}</main>

      <section className="need-help" aria-labelledby="nh-h">
        <div className="wrap nh-in">
          <div className="nh-art" aria-hidden="true"><Icon name="headset" size={40} /></div>
          <div className="nh-text">
            <h2 id="nh-h">{h.t('title')} <TeLine te={h.te('title')} className="nh-te" as="span" /></h2>
            <p>{h.t('body')}</p>
          </div>
          <div className="nh-actions">
            {tel ? <a className={cx('btn btn-forest btn-lg')} href={`tel:${tel}`}><Icon name="phone" size={20} />{c.t('call', { number: tel })}</a> : null}
            {ctx.site.grievance_url ? (
              <a className={cx('btn btn-light btn-lg')} href={ctx.site.grievance_url} target="_blank" rel="noopener noreferrer">
                {h.t('pgrs')} <Icon name="external" size={18} /><span className={cx('sr-only')}> ({c.t('opensNewTab')})</span>
              </a>
            ) : (
              <p className="nh-pending">{h.t('pgrsPending')}</p>
            )}
          </div>
        </div>
      </section>

      <footer className="site-footer">
        <Art name="hills-light" className="hills" />
        <div className="wrap ft-top">
          <div className="ft-brand">
            <div className="ft-logos"><span className="ft-logo"><img src="/brand/ap-emblem.png" alt={c.t('emblemAlt')} width={58} height={58} loading="lazy" decoding="async" /></span></div>
            <p className="ft-name">DRDA {ctx.site.name_en}</p>
            <p className="ft-te te" lang="te">{chromeTe.t('brandSub')} · {pick('te', ctx.site.name_en, ctx.site.name_te)}</p>
            <p className="ft-addr"><Icon name="pin" size={16} />
              <span>{drda?.address_en || drda?.address_te ? pick(locale, drda.address_en, drda.address_te) : f.t('addressPending')}<br />{f.t('state', { district })}</span>
            </p>
            {tel ? <p className="ft-addr"><Icon name="phone" size={16} /><span>{c.t('helpline')} <a href={`tel:${tel}`}>{tel}</a></span></p> : null}
            <div className="ft-serp"><img src="/brand/serp-logo.png" alt={c.t('serpLogoAlt')} width={40} height={40} loading="lazy" decoding="async" /><span>{f.t('serpLine')}</span></div>
          </div>
          <nav className="ft-cols" aria-label={f.t('footerNav')}>
            {[
              { h: f.t('colSchemes'), links: [[m.t('allSchemes'), L('schemes', 'ps-list')], [c.t('eligible'), L('schemes', 'ps-finder')], [cat.t('loan'), L('schemes', 'cat-loan')], [cat.t('skill'), L('schemes', 'cat-skill')]] },
              { h: f.t('colServices'), links: [[n.t('business'), L('start-a-business')], [m.t('chc'), L('livelihoods', 'ps-chc')], [m.t('tenders'), L('updates', 'tender')], [c.t('forBuyers'), L('for-buyers')]] },
              { h: f.t('colAbout'), links: [[m.t('districtProfile'), L('about', 'ps-district')], [m.t('drdaProfile'), L('about', 'ps-drda')], [m.t('whosWho'), L('about', 'ps-whos-who')], [n.t('projects'), L('projects')]] },
              { h: f.t('colHelp'), links: [[f.t('contactUs'), L('contact')], [f.t('mandalOffice'), L('contact', 'ps-mandal')], [f.t('help'), L('help')], [f.t('sitemap'), L('sitemap')]] },
            ].map((col) => (
              <div className="ft-col" key={col.h}>
                <h2 className="ft-h">{col.h}</h2>
                <ul>{col.links.map(([label, to]) => <li key={to}><a href={to}>{label}</a></li>)}</ul>
              </div>
            ))}
          </nav>
        </div>
        <div className="ft-bottom">
          <div className="wrap">
            <h2 className={cx('sr-only')}>{f.t('policies')}</h2>
            <ul className="ft-policies">
              {([['accessibility', 'accessibility'], ['privacy', 'privacy'], ['copyright', 'copyright'], ['hyperlink-policy', 'hyperlink'], ['terms', 'terms'], ['sitemap', 'sitemap'], ['help', 'help'], ['screen-reader-access', null]] as const).map(([p, key]) => (
                <li key={p}><a className="pd-flink" href={L(p)}>{key ? f.t(key) : c.t('screenReader')}</a></li>
              ))}
            </ul>
            <div className="ft-meta">
              {lastUpdated ? <p>{f.t('lastUpdated', { date: lastUpdated })}</p> : null}
              <p>{f.t('owned', { district })} {f.t('notTracked')}</p>
              <p className="ft-lang"><a href={sitePath(ctx.base, other, page)} lang={other} hrefLang={other}>{other === 'te' ? cm.t('langTe') : cm.t('langEn')}</a></p>
            </div>
          </div>
        </div>
      </footer>
      <NavBehaviour />
    </div>
  );
}
