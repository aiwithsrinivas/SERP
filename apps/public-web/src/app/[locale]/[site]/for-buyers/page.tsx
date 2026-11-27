import type { Metadata } from 'next';
import type { LotKind } from '@serp/db';
import { JsonLd } from '@/components/json-ld';
import { Empty, HeroFacts, More, Note, PageHero, SecHead } from '@/components/site/bits';
import { ContactDrda, LotCard, SupplyCalendar } from '@/components/site/buyers';
import { districtName, SiteShell } from '@/components/site/chrome';
import { loadBuyerLots, loadOffices } from '@/server/data';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams, type SiteParams } from '@/server/page';
import { href } from '@/server/site';

export const revalidate = 300;

export async function generateMetadata(props: SiteParams): Promise<Metadata> {
  const ctx = await siteFromParams(props);
  return pageMetadata(ctx, 'for-buyers', (await texts(ctx.locale, 'site.buyers')).t('crumb'));
}

const KINDS: { kind: LotKind; key: 'produce' | 'products' | 'services' }[] = [
  { kind: 'produce', key: 'produce' }, { kind: 'product', key: 'products' }, { kind: 'service', key: 'services' },
];
const todayIST = () => new Date(Date.now() + 5.5 * 3_600_000).toISOString().slice(0, 10);

/**
 * For buyers (ADR-19), read-only: the district's PUBLISHED lots from public_site.buyer_lots (no producer, mandal or village),
 * grouped by kind, with the supply calendar and how to contact the DRDA. There is no enquiry form on the public site
 * (CLAUDE.md principle 10, OPEN_DECISIONS #141): buyers call or write to the DRDA and staff enter the enquiry in the portal.
 * With no published lot the designed "coming soon" state is shown.
 */
export default async function BuyersPage(props: SiteParams) {
  const ctx = await siteFromParams(props);
  const { locale } = ctx;
  const [b, c, nav, lv, lots, offices] = await Promise.all([
    texts(locale, 'site.buyers'), texts(locale, 'site.chrome'), texts(locale, 'site.nav'), texts(locale, 'site.live'),
    loadBuyerLots(ctx.site.code), loadOffices(ctx.site.code),
  ]);
  const district = districtName(ctx);
  return (
    <SiteShell ctx={ctx} page="for-buyers">
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: b.t('crumb'), page: 'for-buyers' }])} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: b.t('crumb') }]}
        eyebrow={{ icon: 'handHeart', text: b.t('eyebrow') }}
        title={b.t('title')}
        te={b.te('title')}
        lead={b.t('lead')}
        tone="river"
        side={<HeroFacts facts={[
          { icon: 'shield', title: b.t('fact1'), text: b.t('fact1d') },
          { icon: 'lock', title: b.t('fact2'), text: b.t('fact2d') },
          { icon: 'map', title: b.t('fact3'), text: b.t('fact3d') },
        ]} />}
      />
      <div className="wrap" style={{ paddingBlock: '44px 88px' }}>
        {lots.length === 0 ? (
          <Empty icon="package" title={b.t('emptyTitle', { district })}
            links={<><More href={href(ctx, 'livelihoods', 'ps-fpo')}>{b.t('howProducers')}</More><More href={href(ctx, 'contact')}>{b.t('contactDrda')}</More></>}>
            {b.t('emptyBody')}
          </Empty>
        ) : (
          <section aria-labelledby="lots-h" data-testid="buyer-lots">
            <SecHead id="lots-h" eyebrow={{ icon: 'package', text: b.t('lotsEyebrow') }} title={b.t('lotsTitle', { district })}
              te={b.te('lotsTitle', { district: ctx.site.name_te ?? ctx.site.name_en })} lead={b.t('lotsCount', { n: lots.length })} />
            {KINDS.map(({ kind, key }) => {
              const inKind = lots.filter((l) => l.kind === kind);
              if (inKind.length === 0) return null;
              return (
                <section key={kind} className="byr-rel" aria-labelledby={`lots-${kind}`}>
                  <h3 id={`lots-${kind}`} style={{ margin: '24px 0 14px' }}>{b.t(key)} ({inKind.length})</h3>
                  <ul className="byr-grid">
                    {inKind.map((l) => <li key={l.code}><LotCard ctx={ctx} lot={l} /></li>)}
                  </ul>
                </section>
              );
            })}
            <div style={{ marginTop: 32 }}><SupplyCalendar ctx={ctx} lots={lots} today={todayIST()} /></div>
          </section>
        )}
        <div style={{ marginTop: 32 }}><ContactDrda ctx={ctx} offices={offices} /></div>
        <section className="pd-sub" aria-labelledby="bh-h" style={{ marginTop: 48 }}>
          <SecHead id="bh-h" eyebrow={{ icon: 'route', text: b.t('howEyebrow') }} title={b.t('howTitle')} te={b.te('howTitle')} />
          <ol className="how3 plain">
            {[1, 2, 3, 4].map((n) => <li key={n}><h3>{b.t(`how${n}`)}</h3><p>{b.t(`how${n}d`)}</p></li>)}
          </ol>
        </section>
        <Note>{b.t('quantityNote')}</Note>
        <Note>{b.t('enquiryNote')}</Note>
        <p className="note-line"><More href={href(ctx, 'livelihoods')}>{lv.t('fpoMore')}</More></p>
      </div>
    </SiteShell>
  );
}
