import type { Metadata } from 'next';
import { JsonLd } from '@/components/json-ld';
import { Empty, HeroFacts, More, Note, PageHero, SecHead } from '@/components/site/bits';
import { districtName, SiteShell } from '@/components/site/chrome';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams, type SiteParams } from '@/server/page';
import { href } from '@/server/site';

export const revalidate = 300;

export async function generateMetadata(props: SiteParams): Promise<Metadata> {
  const ctx = await siteFromParams(props);
  return pageMetadata(ctx, 'for-buyers', (await texts(ctx.locale, 'site.buyers')).t('crumb'));
}

/**
 * For buyers (ADR-19), read-only in this slice: no purchase enquiry form. Buyer lots will come only from the producer-
 * free view mkt.v_public_lots (not built yet), so the page shows the designed empty state and how buying works.
 * Producer names, villages, mandals and counts are never shown here.
 */
export default async function BuyersPage(props: SiteParams) {
  const ctx = await siteFromParams(props);
  const { locale } = ctx;
  const [b, c, nav, lv] = await Promise.all([texts(locale, 'site.buyers'), texts(locale, 'site.chrome'), texts(locale, 'site.nav'), texts(locale, 'site.live')]);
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
        <Empty icon="package" title={b.t('emptyTitle', { district: districtName(ctx) })}
          links={<><More href={href(ctx, 'livelihoods', 'ps-fpo')}>{b.t('howProducers')}</More><More href={href(ctx, 'contact')}>{b.t('contactDrda')}</More></>}>
          {b.t('emptyBody')}
        </Empty>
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
