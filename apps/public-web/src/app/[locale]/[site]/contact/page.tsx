import type { Metadata } from 'next';
import { Icon } from '@/components/icon';
import { JsonLd } from '@/components/json-ld';
import { Badge, Note, PageHero, SecHead } from '@/components/site/bits';
import { helplineOf, SiteShell } from '@/components/site/chrome';
import { cx } from '@/lib/cx';
import { pick } from '@/lib/content';
import { loadMandals, loadOffices } from '@/server/data';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams, type SiteParams } from '@/server/page';
import { href } from '@/server/site';

export const revalidate = 300;

export async function generateMetadata(props: SiteParams): Promise<Metadata> {
  const ctx = await siteFromParams(props);
  return pageMetadata(ctx, 'contact', (await texts(ctx.locale, 'site.contact')).t('title'));
}

const tel = (phone: string) => `tel:${phone.replace(/[^0-9+]/g, '')}`;

/**
 * Contact: helpline and grievance link from core.settings, the DRDA office from content.offices (published only), and
 * the mandal office finder over every LGD mandal of the district. Office details show "to be published" until then.
 */
export default async function ContactPage(props: SiteParams) {
  const ctx = await siteFromParams(props);
  const { locale } = ctx;
  const [ct, c, nav, cm, help] = await Promise.all([
    texts(locale, 'site.contact'), texts(locale, 'site.chrome'), texts(locale, 'site.nav'), texts(locale, 'site.common'), texts(locale, 'site.help'),
  ]);
  const [mandals, offices] = await Promise.all([loadMandals(ctx.site.code), loadOffices(ctx.site.code)]);
  const drda = offices.find((o) => o.kind === 'drda') ?? null;
  const helpline = helplineOf(ctx);
  const P = (en: string | null, te: string | null) => pick(locale, en, te);

  return (
    <SiteShell ctx={ctx} page="contact">
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: ct.t('crumb'), page: 'contact' }])} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: ct.t('crumb') }]}
        eyebrow={{ icon: 'phone', text: ct.t('eyebrow') }}
        title={ct.t('title')}
        te={ct.te('title')}
        lead={ct.t('lead')}
        art="st1"
      />
      <div className="wrap" style={{ paddingBottom: 88 }}>
        <div className="contact-grid">
          {helpline ? (
            <div className={cx('ccard hot')}>
              <span className="ic-tile"><Icon name="headset" size={26} /></span>
              <h2>{ct.t('helpline')}</h2>
              <a className={cx('big')} href={`tel:${helpline}`}>{helpline}</a>
              <p>{ct.t('helplineBody')}</p>
              <a className={cx('btn btn-mango btn-sm')} href={`tel:${helpline}`} style={{ marginTop: 12 }}><Icon name="phone" size={16} />{ct.t('callNow')}</a>
            </div>
          ) : null}
          <div className="ccard">
            <span className="ic-tile"><Icon name="building" size={26} /></span>
            <h2>{ct.t('office')}</h2>
            {drda ? (
              <>
                <p>{P(drda.name_en, drda.name_te)}</p>
                {P(drda.address_en, drda.address_te) ? <p>{P(drda.address_en, drda.address_te)}</p> : null}
                {P(drda.hours_en, drda.hours_te) ? <p>{P(drda.hours_en, drda.hours_te)}</p> : null}
                {drda.phone ? <p><a href={tel(drda.phone)}>{drda.phone}</a></p> : null}
              </>
            ) : <p>{ct.t('officePending')} <Badge>{cm.t('comingSoon')}</Badge></p>}
          </div>
          <div className="ccard">
            <span className="ic-tile"><Icon name="shield" size={26} /></span>
            <h2>{ct.t('grievance')}</h2>
            <p>{ct.t('grievanceBody')}</p>
            {ctx.site.grievance_url ? (
              <a className={cx('btn btn-outline btn-sm')} style={{ marginTop: 12 }} href={ctx.site.grievance_url} target="_blank" rel="noopener noreferrer">
                {ct.t('openPgrs')} <Icon name="external" size={16} /><span className={cx('sr-only')}> ({c.t('opensNewTab')})</span>
              </a>
            ) : <p className="tbc">{help.t('pgrsPending')}</p>}
          </div>
          <div className="ccard">
            <span className="ic-tile"><Icon name="mail" size={26} /></span>
            <h2>{ct.t('email')}</h2>
            {drda?.email ? <p><a href={`mailto:${drda.email}`}>{drda.email}</a></p> : <p>{ct.t('emailPending')} <Badge>{cm.t('comingSoon')}</Badge></p>}
          </div>
        </div>

        <section id="ps-mandal" aria-labelledby="mf-h" style={{ marginTop: 64, scrollMarginTop: 90 }}>
          <SecHead id="mf-h" eyebrow={{ icon: 'pin', text: ct.t('mandalEyebrow') }} title={ct.t('mandalTitle')} te={ct.te('mandalTitle')} lead={ct.t('mandalLead')} />
          {mandals.length > 0 ? (
            <>
              <ul className="mandal-list">
                {mandals.map((m) => {
                  const name = P(m.name_en, m.name_te);
                  const has = Boolean(m.office_name_en || m.office_name_te);
                  return (
                    <li key={m.id}>
                      <details>
                        <summary><span>{ct.t('mandalOffice', { mandal: name })} {m.lgd_code ? <span className="lgd">LGD {m.lgd_code}</span> : null}</span><Icon name="chevDown" size={18} /></summary>
                        <dl>
                          <dt>{ct.t('whoToAsk')}</dt><dd>{ct.t('whoToAskD')}</dd>
                          {has ? (
                            <>
                              <dt>{ct.t('address')}</dt><dd>{P(m.office_name_en, m.office_name_te)}{P(m.office_address_en, m.office_address_te) ? `, ${P(m.office_address_en, m.office_address_te)}` : ''}</dd>
                              {m.office_phone ? <><dt>{ct.t('phone')}</dt><dd><a href={tel(m.office_phone)}>{m.office_phone}</a></dd></> : null}
                              {P(m.office_hours_en, m.office_hours_te) ? <><dt>{ct.t('hours')}</dt><dd>{P(m.office_hours_en, m.office_hours_te)}</dd></> : null}
                              {P(m.office_services_en, m.office_services_te) ? <><dt>{ct.t('services')}</dt><dd>{P(m.office_services_en, m.office_services_te)}</dd></> : null}
                            </>
                          ) : (
                            <><dt>{ct.t('address')}</dt><dd>{ct.t('officeDetailsPending')}</dd></>
                          )}
                        </dl>
                      </details>
                    </li>
                  );
                })}
              </ul>
              <Note>{ct.t('mandalSource', { count: mandals.length })}</Note>
            </>
          ) : <p className="pd-empty-line" role="status">{ct.t('noMandals')}</p>}
        </section>
      </div>
    </SiteShell>
  );
}
