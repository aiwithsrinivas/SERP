import type { Metadata } from 'next';
import { Art } from '@/components/art';
import { Icon, type IconName } from '@/components/icon';
import { JsonLd } from '@/components/json-ld';
import { Empty, More, Note, PageHero, SecHead, TeLine } from '@/components/site/bits';
import { districtName, SiteShell } from '@/components/site/chrome';
import { cx } from '@/lib/cx';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams, type SiteParams } from '@/server/page';
import { href } from '@/server/site';

export const revalidate = 300;

export async function generateMetadata(props: SiteParams): Promise<Metadata> {
  const ctx = await siteFromParams(props);
  return pageMetadata(ctx, 'livelihoods', (await texts(ctx.locale, 'site.livelihoods')).t('title'));
}

export default async function LivelihoodsPage(props: SiteParams) {
  const ctx = await siteFromParams(props);
  const { locale } = ctx;
  const [lp, lv, c, nav, m, cm] = await Promise.all([
    texts(locale, 'site.livelihoods'), texts(locale, 'site.live'), texts(locale, 'site.chrome'), texts(locale, 'site.nav'),
    texts(locale, 'site.menu'), texts(locale, 'site.common'),
  ]);
  const district = districtName(ctx);
  const flow = (k: 'fpo' | 'chc' | 'ifc', icons: IconName[]) => (
    <ol className="flow">{icons.map((icon, i) => <li key={icon}><span className="fl-ic"><Icon name={icon} size={20} /></span><span className="fl-l">{lv.t(`${k}Flow${i + 1}`)}</span></li>)}</ol>
  );
  return (
    <SiteShell ctx={ctx} page="livelihoods">
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: lp.t('crumb'), page: 'livelihoods' }])} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: lp.t('crumb') }]}
        eyebrow={{ icon: 'sprout', text: lp.t('eyebrow') }}
        title={lp.t('title')}
        te={lp.te('title')}
        lead={lp.t('lead')}
        art="st7"
        actions={
          <nav className="anchor-nav" aria-label={c.t('onThisPage')}>
            <a href="#ps-fpo"><Icon name="warehouse" size={18} />{m.t('fpo')}</a>
            <a href="#ps-chc"><Icon name="tractor" size={18} />{m.t('chc')}</a>
            <a href="#ps-ifc"><Icon name="cluster" size={18} />{m.t('ifc')}</a>
          </nav>
        }
      />
      <section className="blk" id="ps-fpo" aria-labelledby="fpo-h">
        <div className="wrap">
          <div className="lv-explain">
            <div className="lv-ex-text">
              <SecHead id="fpo-h" eyebrow={{ icon: 'warehouse', text: `01 · ${lv.t('fpoShort')}` }} title={lv.t('fpo')} te={lv.te('fpo')} lead={lv.t('fpoBody')} />
              {flow('fpo', ['users', 'package', 'store'])}
            </div>
            <div className="lv-ex-art lv-fpo" aria-hidden="true"><Art name="vg-fpo" className="vg" /></div>
          </div>
          <Empty icon="warehouse" title={cm.t('comingSoon')} links={<More href={href(ctx, 'for-buyers')}>{lp.t('buyersLink')}</More>}>{lp.t('fpoListPending', { district })}</Empty>
        </div>
      </section>
      <section className="blk blk-alt" id="ps-chc" aria-labelledby="chc-h">
        <div className="wrap">
          <div className="lv-explain is-flip">
            <div className="lv-ex-text">
              <SecHead id="chc-h" eyebrow={{ icon: 'tractor', text: `02 · ${lv.t('chcShort')}` }} title={lv.t('chc')} te={lv.te('chc')} lead={lv.t('chcBody')} />
            </div>
            <div className="lv-ex-art lv-chc" aria-hidden="true"><Art name="vg-chc" className="vg" /></div>
          </div>
          <ol className="how3 plain">
            {[1, 2, 3].map((n) => <li key={n}><h3>{lp.t(`chcSteps${n}`)}</h3><p>{lp.t(`chcSteps${n}d`)}</p></li>)}
          </ol>
          <Empty icon="tractor" title={cm.t('comingSoon')} links={<More href={href(ctx, 'contact', 'ps-mandal')}>{(await texts(locale, 'site.footer')).t('mandalOffice')}</More>}>{lp.t('chcPending')}</Empty>
        </div>
      </section>
      <section className="blk" id="ps-ifc" aria-labelledby="ifc-h">
        <div className="wrap">
          <div className="lv-explain">
            <div className="lv-ex-text">
              <SecHead id="ifc-h" eyebrow={{ icon: 'cluster', text: `03 · ${lv.t('ifcShort')}` }} title={lv.t('ifc')} te={lv.te('ifc')} lead={lv.t('ifcBody')} />
            </div>
            <div className="lv-ex-art lv-ifc" aria-hidden="true"><Art name="vg-ifc" className="vg" /></div>
          </div>
          <div className={cx('grid-3')}>
            {([['wheat', 'leaf', 'ifcCrops'], ['cow', 'mango', 'ifcLivestock'], ['leaf', 'river', 'ifcGardens']] as const).map(([icon, tone, key]) => (
              <div className={`fcard tone-${tone}`} key={key}>
                <span className="ic-tile"><Icon name={icon} size={24} /></span>
                <h3>{lp.t(key)}</h3>
                <TeLine te={lp.te(key)} as="span" className="te" />
                <p>{lp.t(`${key}D`)}</p>
              </div>
            ))}
          </div>
          <div style={{ marginTop: 28 }}><Empty icon="cluster" title={cm.t('comingSoon')}>{lp.t('ifcPending')}</Empty></div>
          <Note>{lp.t('lscNote')}</Note>
        </div>
      </section>
    </SiteShell>
  );
}
