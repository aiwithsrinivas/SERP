import type { Metadata } from 'next';
import { Art } from '@/components/art';
import { Icon } from '@/components/icon';
import { JsonLd } from '@/components/json-ld';
import { Empty, Eyebrow, More, Note, PageHero, SecHead, TeLine } from '@/components/site/bits';
import { CATEGORY_LOOK, SchemeCard } from '@/components/site/cards';
import { districtName, helplineOf, SiteShell } from '@/components/site/chrome';
import { cx } from '@/lib/cx';
import { AUDIENCES, CATEGORIES, schemeCounts } from '@/lib/content';
import { loadPages } from '@/server/data';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams, type SiteParams } from '@/server/page';
import { href } from '@/server/site';

export const revalidate = 300;

export async function generateMetadata(props: SiteParams): Promise<Metadata> {
  const ctx = await siteFromParams(props);
  return pageMetadata(ctx, 'schemes', (await texts(ctx.locale, 'site.schemes')).t('title'));
}

const AUD_LOOK = { women: { art: 'st1', tone: 'mango' }, farmers: { art: 'st3', tone: 'leaf' }, youth: { art: 'st4', tone: 'river' }, entrepreneurs: { art: 'st6', tone: 'terra' } } as const;

export default async function SchemesPage(props: SiteParams) {
  const ctx = await siteFromParams(props);
  const { locale } = ctx;
  const [s, c, nav, aud, cat] = await Promise.all([
    texts(locale, 'site.schemes'), texts(locale, 'site.chrome'), texts(locale, 'site.nav'), texts(locale, 'site.aud'), texts(locale, 'site.cat'),
  ]);
  const schemes = await loadPages(ctx.site.code, 'scheme');
  const counts = schemeCounts(schemes);
  const tel = helplineOf(ctx);
  const district = districtName(ctx);

  return (
    <SiteShell ctx={ctx} page="schemes">
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: s.t('crumb'), page: 'schemes' }])} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: s.t('crumb') }]}
        eyebrow={{ icon: 'layers', text: s.t('eyebrow') }}
        title={s.t('title')}
        te={s.te('title')}
        lead={s.t('lead')}
        art="st3"
        tone="mango"
        actions={
          <div className="ph-actions">
            <a className={cx('btn btn-forest btn-lg')} href="#ps-finder"><Icon name="checkCircle" size={20} />{c.t('eligible')}</a>
            {tel ? <a className={cx('btn btn-outline btn-lg')} href={`tel:${tel}`}><Icon name="phone" size={18} />{s.t('askOn', { number: tel })}</a> : null}
          </div>
        }
      />
      <div className="wrap" style={{ paddingBlock: '48px 88px' }}>
        <section className="finder" id="ps-finder" aria-labelledby="f-h">
          <div>
            <Eyebrow icon="checkCircle" light>{s.t('finderEyebrow')}</Eyebrow>
            <h2 id="f-h">{s.t('finderTitle')}</h2>
            <TeLine te={s.te('finderTitle')} className="te" />
            <p className="lead2">{schemes.length > 0 ? s.t('finderLead') : s.t('finderPending', { district })}</p>
          </div>
          {schemes.length > 0 ? (
            <nav aria-label={s.t('byWho')}>
              <ul className="upd-jump">
                {AUDIENCES.map((a) => <li key={a}><a className="fchip" href={`#for-${a}`}>{aud.t(`${a}Me`)} <span className="n">{counts.byAudience[a]}</span></a></li>)}
              </ul>
            </nav>
          ) : (
            tel ? <a className={cx('btn btn-mango')} href={`tel:${tel}`}><Icon name="phone" size={18} />{c.t('call', { number: tel })}</a> : null
          )}
          <p className="finder-note"><Icon name="info" size={16} />{s.t('finderNote')}</p>
        </section>

        <section id="ps-list" aria-labelledby="by-who" style={{ marginTop: 64, scrollMarginTop: 90 }}>
          <SecHead id="by-who" eyebrow={{ icon: 'users', text: s.t('browse') }} title={s.t('byWho')} te={s.te('byWho')} />
          <ul className="aud-grid plain">
            {AUDIENCES.map((a) => (
              <li key={a} id={`for-${a}`}>
                <a className={cx('aud', `tone-${AUD_LOOK[a].tone}`)} href={`#for-${a}-list`}>
                  <span className="aud-art" aria-hidden="true"><Art name={AUD_LOOK[a].art} /></span>
                  <span className="aud-t">{aud.t(a)}</span>
                  <TeLine te={aud.te(a)} as="span" className="te" />
                  <span className="aud-n">{s.t('count', { count: counts.byAudience[a] })}</span>
                </a>
              </li>
            ))}
          </ul>
          <h3 className="block-h" style={{ fontSize: '1.25rem', marginTop: 36 }} id="by-cat">{s.t('byCategory')}</h3>
          <ul className="cat-bar upd-jump" aria-labelledby="by-cat">
            {CATEGORIES.map((k) => (
              <li key={k} id={`cat-${k}`}><a className="fchip" href={`#cat-${k}-list`}><Icon name={CATEGORY_LOOK[k].icon} size={18} />{cat.t(k)} <span className="n">{counts.byCategory[k]}</span></a></li>
            ))}
          </ul>

          {schemes.length > 0 ? (
            <>
              {CATEGORIES.filter((k) => counts.byCategory[k] > 0).map((k) => (
                <section key={k} id={`cat-${k}-list`} aria-labelledby={`cat-${k}-h`} style={{ marginTop: 36 }}>
                  <h3 id={`cat-${k}-h`} className="block-h">{cat.t(k)}</h3>
                  <ul className="scheme-grid">
                    {schemes.filter((x) => x.category === k).map((x) => <li key={x.id}><SchemeCard ctx={ctx} scheme={x} /></li>)}
                  </ul>
                </section>
              ))}
              {schemes.some((x) => !x.category || !(CATEGORIES as readonly string[]).includes(x.category)) ? (
                <section aria-labelledby="cat-other-h" style={{ marginTop: 36 }}>
                  <h3 id="cat-other-h" className="block-h">{s.t('listTitle')}</h3>
                  <ul className="scheme-grid">
                    {schemes.filter((x) => !x.category || !(CATEGORIES as readonly string[]).includes(x.category)).map((x) => <li key={x.id}><SchemeCard ctx={ctx} scheme={x} /></li>)}
                  </ul>
                </section>
              ) : null}
              {AUDIENCES.map((a) => <span key={a} id={`for-${a}-list`} />)}
            </>
          ) : (
            <div style={{ marginTop: 28 }} id="for-women-list">
              <Empty icon="layers" title={s.t('emptyTitle')}
                links={<>{tel ? <More href={`tel:${tel}`}>{s.t('emptyAsk')}</More> : null}<More href={href(ctx, 'contact')}>{s.t('emptyContact')}</More></>}>
                {s.t('emptyBody', { district })}
              </Empty>
              {AUDIENCES.filter((a) => a !== 'women').map((a) => <span key={a} id={`for-${a}-list`} />)}
              {CATEGORIES.map((k) => <span key={k} id={`cat-${k}-list`} />)}
            </div>
          )}
          <Note>{s.t('officialList')}</Note>
          <Note icon="shield"><strong>{s.t('stayTitle')}</strong> {s.t('stayBody')}</Note>
        </section>
      </div>
    </SiteShell>
  );
}
