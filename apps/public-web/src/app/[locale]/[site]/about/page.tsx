import type { Metadata } from 'next';
import { formatDate } from '@serp/i18n';
import { JsonLd } from '@/components/json-ld';
import { Icon, type IconName } from '@/components/icon';
import { Badge, ContentSec, Empty, More, Note, PageHero, Prose, TeLine, WithToc } from '@/components/site/bits';
import { Glance, LeaderGrid } from '@/components/site/cards';
import { districtName, helplineOf, SiteShell } from '@/components/site/chrome';
import { cx } from '@/lib/cx';
import { paragraphs, pick } from '@/lib/content';
import { loadFigures, loadPage, loadPeople } from '@/server/data';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams, type SiteParams } from '@/server/page';
import { href } from '@/server/site';

export const revalidate = 300;

export async function generateMetadata(props: SiteParams): Promise<Metadata> {
  const ctx = await siteFromParams(props);
  const a = await texts(ctx.locale, 'site.about');
  return pageMetadata(ctx, 'about', a.t('title', { district: districtName(ctx) }));
}

const AREAS: [IconName, string, string][] = [['users', 'leaf', 'inst'], ['bank', 'mango', 'fin'], ['sprout', 'river', 'liv'], ['handHeart', 'terra', 'soc']];
const LADDER: [IconName, string][] = [['bank', 'serp'], ['building', 'drda'], ['briefcase', 'ms'], ['users', 'vo'], ['handHeart', 'shg']];

export default async function AboutPage(props: SiteParams) {
  const ctx = await siteFromParams(props);
  const { locale } = ctx;
  const code = ctx.site.code;
  const [a, c, cm, nav] = await Promise.all([texts(locale, 'site.about'), texts(locale, 'site.chrome'), texts(locale, 'site.common'), texts(locale, 'site.nav')]);
  const [districtPage, drdaPage, people, figures] = await Promise.all([
    loadPage(code, 'page', 'district-profile'), loadPage(code, 'page', 'drda-profile'), loadPeople(code), loadFigures(code),
  ]);
  const district = districtName(ctx);
  const tel = helplineOf(ctx);
  const team = people.filter((p) => p.kind === 'team');
  const body = (p: typeof districtPage) => paragraphs(p ? pick(locale, p.body_en, p.body_te) : null);

  return (
    <SiteShell ctx={ctx} page="about">
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: a.t('crumb'), page: 'about' }])} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: a.t('crumb') }]}
        eyebrow={{ icon: 'building', text: a.t('eyebrow') }}
        title={a.t('title', { district })}
        te={a.te('title', { district: pick('te', ctx.site.name_en, ctx.site.name_te) })}
        lead={a.t('lead')}
        art="st1"
      />
      <WithToc
        title={c.t('onThisPage')}
        items={[{ id: 'district', label: a.t('district') }, { id: 'drda', label: a.t('drda') }, { id: 'serp', label: a.t('serp') }, { id: 'team', label: a.t('team') }, { id: 'whos-who', label: a.t('whosWho') }]}
        help={{ title: c.t('tocHelpTitle'), body: c.t('tocHelpBody'), call: c.t('call', { number: tel ?? '' }), tel }}
      >
        <ContentSec id="district" title={a.t('district')} te={a.te('district')}>
          {districtPage ? <Prose paragraphs={body(districtPage)} /> : <Prose><p>{a.t('districtPending')} <Badge>{cm.t('comingSoon')}</Badge></p></Prose>}
          <Glance ctx={ctx} figures={figures} variant="row" />
        </ContentSec>

        <ContentSec id="drda" title={a.t('drda')} te={a.te('drda')}>
          {drdaPage ? <Prose paragraphs={body(drdaPage)} /> : <Prose><p>{a.t('drdaTemplate', { district })} <Badge>{cm.t('template')}</Badge></p></Prose>}
          <div className={cx('grid-4')} style={{ marginTop: 22 }}>
            {AREAS.map(([icon, tone, key]) => (
              <div className={`fcard tone-${tone}`} key={key}>
                <span className="ic-tile"><Icon name={icon} size={24} /></span>
                <h3>{a.t(`areas.${key}`)}</h3>
                <TeLine te={a.te(`areas.${key}`)} as="span" className="te" />
                <p>{a.t(`areas.${key}D`)}</p>
              </div>
            ))}
          </div>
          <h3 className="block-h" style={{ fontSize: '1.25rem', marginTop: 34 }}>{a.t('ladderTitle')}</h3>
          <ol className="ladder">
            {LADDER.map(([icon, key]) => (
              <li key={key}><span className="ld-ic"><Icon name={icon} size={20} /></span><span><strong>{a.t(`ladder.${key}`)}</strong><span>{a.t(`ladder.${key}L`)}</span></span></li>
            ))}
          </ol>
        </ContentSec>

        <ContentSec id="serp" title={a.t('serp')} te={a.te('serp')} lead={a.t('serpLead')}>
          <Empty icon="spark" title={cm.t('comingSoon')} links={<More href="https://serp.ap.gov.in" external>{a.t('serpVisit')}</More>}>{a.t('serpPending')}</Empty>
        </ContentSec>

        <ContentSec id="team" title={a.t('team')} te={a.te('team')} lead={a.t('teamLead')}>
          {team.length > 0 ? (
            <div className={cx('tbl-wrap')}>
              <table className="tbl">
                <caption className={cx('sr-only')}>{a.t('team')}</caption>
                <thead><tr><th scope="col">{a.t('designation')}</th><th scope="col">{a.t('officeNumber')}</th></tr></thead>
                <tbody>
                  {team.map((p) => (
                    <tr key={p.id}>
                      <th scope="row">{pick(locale, p.designation_en, p.designation_te)}</th>
                      <td>{p.office_phone ? <a href={`tel:${p.office_phone.replace(/[^0-9+]/g, '')}`}>{p.office_phone}</a> : cm.t('toBePublished')}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          ) : (
            <Empty icon="briefcase" title={cm.t('comingSoon')}>{a.t('teamPending')}</Empty>
          )}
        </ContentSec>

        <ContentSec id="whos-who" title={a.t('whosWho')} te={a.te('whosWho')}>
          <div style={{ marginTop: 22 }}><LeaderGrid ctx={ctx} people={people} /></div>
          <Note>{(await texts(locale, 'site.home')).t('leadersNote')}</Note>
        </ContentSec>
        {districtPage || drdaPage ? (
          <p className="page-updated">{cm.t('pageUpdated', { date: formatDate((districtPage ?? drdaPage)?.updated_at ?? '', locale) })}</p>
        ) : null}
      </WithToc>
    </SiteShell>
  );
}
