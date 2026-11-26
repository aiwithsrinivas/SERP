import type { Metadata } from 'next';
import { Icon, type IconName } from '@/components/icon';
import { JsonLd } from '@/components/json-ld';
import { Empty, More, PageHero, SecHead } from '@/components/site/bits';
import { districtName, helplineOf, SiteShell } from '@/components/site/chrome';
import { Journey } from '@/components/site/journey';
import { cx } from '@/lib/cx';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams, type SiteParams } from '@/server/page';
import { href } from '@/server/site';

export const revalidate = 300;

export async function generateMetadata(props: SiteParams): Promise<Metadata> {
  const ctx = await siteFromParams(props);
  return pageMetadata(ctx, 'start-a-business', (await texts(ctx.locale, 'site.business')).t('title'));
}

const HELPERS: [IconName, string][] = [['users', 'vo'], ['headset', 'cc'], ['briefcase', 'apm'], ['cap', 'trainers'], ['bank', 'bank'], ['store', 'drda']];

export default async function BusinessPage(props: SiteParams) {
  const ctx = await siteFromParams(props);
  const { locale } = ctx;
  const [b, c, nav, cm] = await Promise.all([texts(locale, 'site.business'), texts(locale, 'site.chrome'), texts(locale, 'site.nav'), texts(locale, 'site.common')]);
  const tel = helplineOf(ctx);
  return (
    <SiteShell ctx={ctx} page="start-a-business">
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: b.t('crumb'), page: 'start-a-business' }])} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: b.t('crumb') }]}
        eyebrow={{ icon: 'briefcase', text: b.t('eyebrow') }}
        title={b.t('title')}
        te={b.te('title')}
        lead={b.t('lead')}
        art="st6"
        tone="terra"
        actions={
          <div className="ph-actions">
            <a className={cx('btn btn-forest btn-lg')} href="#ps-journey">{(await texts(locale, 'site.home')).t('seeSteps')} <Icon name="arrowDown" size={18} /></a>
            {tel ? <a className={cx('btn btn-outline btn-lg')} href={`tel:${tel}`}><Icon name="phone" size={18} />{c.t('call', { number: tel })}</a> : null}
          </div>
        }
      />
      <Journey ctx={ctx} />
      <section className="section sec-alt" id="ps-compare" aria-labelledby="cmp-h" style={{ scrollMarginTop: 70 }}>
        <div className="wrap">
          <SecHead id="cmp-h" eyebrow={{ icon: 'bank', text: b.t('compareEyebrow') }} title={b.t('compare')} te={b.te('compare')} lead={b.t('compareLead')} />
          <Empty icon="bank" title={b.t('comparePendingTitle')} links={<More href={href(ctx, 'contact', 'ps-mandal')}>{(await texts(locale, 'site.footer')).t('mandalOffice')}</More>}>
            {b.t('comparePending', { district: districtName(ctx) })}
          </Empty>
        </div>
      </section>
      <section className="section" id="ps-help" aria-labelledby="help-h">
        <div className="wrap">
          <SecHead id="help-h" eyebrow={{ icon: 'handHeart', text: b.t('helpEyebrow') }} title={b.t('help')} te={b.te('help')} lead={b.t('helpLead')} />
          <div className="help-grid">
            {HELPERS.map(([icon, key]) => (
              <div className="helper" key={key}>
                <span className="ic-tile"><Icon name={icon} size={24} /></span>
                <div><h3>{b.t(`helpers.${key}`)}</h3><p>{b.t(`helpers.${key}D`)}</p><span className="at">{b.t(`helpers.${key}At`)}</span></div>
              </div>
            ))}
          </div>
        </div>
      </section>
      <section className="section" style={{ paddingTop: 0 }} aria-labelledby="next-h">
        <div className="wrap">
          <div className="place-card">
            <span className="ic-tile"><Icon name="headset" size={26} /></span>
            <div><h2 id="next-h" style={{ fontSize: '1.25rem' }}>{b.t('nextTitle')}</h2><p>{b.t('nextBody')}</p></div>
            {tel ? <a className={cx('btn btn-forest')} href={`tel:${tel}`}><Icon name="phone" size={18} />{c.t('call', { number: tel })}</a> : <span>{cm.t('comingSoon')}</span>}
          </div>
        </div>
      </section>
    </SiteShell>
  );
}
