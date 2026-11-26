import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { Icon } from '@/components/icon';
import { JsonLd } from '@/components/json-ld';
import { ContentSec, HeroFacts, Note, PageHero, WithToc } from '@/components/site/bits';
import { ContactDrda, LotCard, lotPage, lotTexts } from '@/components/site/buyers';
import { helplineOf, SiteShell } from '@/components/site/chrome';
import { loadBuyerLot, loadBuyerLots, loadOffices } from '@/server/data';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams } from '@/server/page';
import { href } from '@/server/site';

export const revalidate = 300;
export const dynamicParams = true;

// Lot pages are generated on first request and then served from the ISR cache.
export async function generateStaticParams() {
  return [];
}

type Params = { params: Promise<{ locale: string; site: string; lot: string }> };
const LOT_CODE = /^[a-z0-9]+(-[a-z0-9]+)*$/;

async function load(props: Params) {
  const ctx = await siteFromParams(props);
  const { lot: raw } = await props.params;
  const code = decodeURIComponent(raw);
  if (!LOT_CODE.test(code) || code.length > 120) notFound();
  const lot = await loadBuyerLot(ctx.site.code, code);
  if (!lot) notFound(); // drafts, checked drafts, withdrawn and removed lots are never shown
  return { ctx, lot };
}

export async function generateMetadata(props: Params): Promise<Metadata> {
  const { ctx, lot } = await load(props);
  const x = await lotTexts(ctx, lot);
  return pageMetadata(ctx, lotPage(lot.code), `${x.name} · ${lot.code}`, `${x.quantity} · ${x.window} · ${x.where}`);
}

/**
 * One published lot (ADR-19): what, how much, when, quality, packing and where (district or state only). The producer is
 * introduced by the DRDA after a match; there is no enquiry form (CLAUDE.md principle 10), only how to contact the DRDA.
 */
export default async function LotPage(props: Params) {
  const { ctx, lot } = await load(props);
  const { locale } = ctx;
  const [x, c, nav, all, offices] = await Promise.all([
    lotTexts(ctx, lot), texts(locale, 'site.chrome'), texts(locale, 'site.nav'), loadBuyerLots(ctx.site.code), loadOffices(ctx.site.code),
  ]);
  const b = x.b;
  const tel = helplineOf(ctx);
  const more = all.filter((l) => l.code !== lot.code).sort((p, q) => Number(q.kind === lot.kind) - Number(p.kind === lot.kind)).slice(0, 3);
  const title = lot.variety ? `${x.name} · ${lot.variety}` : x.name;
  const rows: [string, string][] = [
    [b.t('lotCode'), lot.code],
    [b.t('lotItem'), x.name],
    ...(lot.variety ? [[b.t('lotVariety'), lot.variety] as [string, string]] : []),
    [b.t('lotQuantity'), x.quantity],
    [b.t('cardWindow'), x.window],
    ...(lot.grade ? [[b.t('cardQuality'), lot.grade] as [string, string]] : []),
    ...(lot.certifications.length ? [[b.t('cardCerts'), lot.certifications.join(', ')] as [string, string]] : []),
    ...(lot.packing ? [[b.t('cardPacking'), lot.packing] as [string, string]] : []),
    [b.t('cardWhere'), x.where],
  ];
  return (
    <SiteShell ctx={ctx} page="for-buyers">
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: b.t('crumb'), page: 'for-buyers' }, { name: lot.code, page: lotPage(lot.code) }])} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: b.t('crumb'), href: href(ctx, 'for-buyers') }, { label: lot.code }]}
        eyebrow={{ icon: x.stage === 'service' ? 'briefcase' : x.stage === 'stock' ? 'package' : 'calendar', text: b.t('lotEyebrow', { code: lot.code }) }}
        title={title}
        te={locale === 'en' && lot.commodity_name_te ? lot.commodity_name_te : undefined}
        lead={x.stageLabel}
        tone="river"
        side={<HeroFacts facts={[
          { icon: 'package', title: x.quantity, text: b.t('lotQuantity') },
          { icon: 'calendar', title: x.window, text: b.t('cardWindow') },
          { icon: 'map', title: x.where, text: b.t('cardWhere') },
        ]} />}
      />
      <WithToc
        title={c.t('onThisPage')}
        items={[{ id: 'details', label: b.t('lotDetails') }, { id: 'contact', label: b.t('contactTitle') }, { id: 'next', label: b.t('nextTitle') },
          ...(more.length ? [{ id: 'more', label: b.t('moreLots') }] : [])]}
        help={{ title: c.t('tocHelpTitle'), body: c.t('tocHelpBody'), call: c.t('call', { number: tel ?? '' }), tel }}
      >
        <ContentSec id="details" title={b.t('lotDetails')}>
          <ul className="checklist" data-testid="lot-details">
            {rows.map(([k, v]) => <li key={k}><Icon name="checkCircle" size={20} /><span><strong>{k}:</strong> {v}</span></li>)}
          </ul>
          {x.checked ? <Note icon="shield">{x.checked}</Note> : null}
          <div className="place-card" style={{ marginTop: 18 }}>
            <span className="ic-tile"><Icon name="lock" size={26} /></span>
            <div><h3>{b.t('producerCardTitle')}</h3><p>{b.t('producerCardBody')}</p></div>
          </div>
          <Note>{b.t('lotNotes')}</Note>
        </ContentSec>
        <ContentSec id="contact" title={b.t('contactTitle')}>
          <ContactDrda ctx={ctx} offices={offices} lotCode={lot.code} />
        </ContentSec>
        <ContentSec id="next" title={b.t('nextTitle')}>
          <ol className="how3 plain">
            {[1, 2, 3, 4].map((n) => <li key={n}><h3>{b.t(`how${n}`)}</h3><p>{b.t(`how${n}d`)}</p></li>)}
          </ol>
        </ContentSec>
        {more.length ? (
          <ContentSec id="more" title={b.t('moreLots')}>
            <ul className="byr-grid">{more.map((l) => <li key={l.code}><LotCard ctx={ctx} lot={l} /></li>)}</ul>
            <p className="note-line"><a className="more" href={href(ctx, 'for-buyers')}>{b.t('backToHub')} <Icon name="arrowRight" size={18} /></a></p>
          </ContentSec>
        ) : (
          <p className="note-line"><a className="more" href={href(ctx, 'for-buyers')}>{b.t('backToHub')} <Icon name="arrowRight" size={18} /></a></p>
        )}
      </WithToc>
    </SiteShell>
  );
}
