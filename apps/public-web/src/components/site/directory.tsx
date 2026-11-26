import { sitePath } from '@/lib/site-routing';
import { pick } from '@/lib/content';
import { Icon } from '@/components/icon';
import { Art } from '@/components/art';
import { cx } from '@/lib/cx';
import { texts } from '@/server/i18n';
import type { DirectoryContext } from '@/server/site';

/** The root of a host with no district mapping: the districts whose public site is switched on (ADR-24). */
export async function Directory({ ctx }: { ctx: DirectoryContext }) {
  const [d, c] = await Promise.all([texts(ctx.locale, 'site.directory'), texts(ctx.locale, 'site.chrome')]);
  const other = ctx.locale === 'te' ? 'en' : 'te';
  return (
    <div id="pd-root" className={cx('pd', 'pg-directory', ctx.locale === 'te' && 'is-te')} lang={ctx.locale}>
      <a className="skip" href="#pd-main">{c.t('skip')}</a>
      <div className="gov-strip">
        <div className="wrap gov-in">
          <p className="gov-name"><span>{c.t('govName')}</span></p>
          <ul className="gov-tools">
            <li>
              <div className={cx('seg seg-lang')} role="group" aria-label={c.t('language')}>
                <a href="/te" lang="te" hrefLang="te" aria-current={ctx.locale === 'te' ? 'true' : undefined} className="pd-lang">తెలుగు</a>
                <a href="/en" lang="en" hrefLang="en" aria-current={ctx.locale === 'en' ? 'true' : undefined} className="pd-lang">English</a>
              </div>
            </li>
          </ul>
        </div>
      </div>
      <main id="pd-main" tabIndex={-1}>
        <section className="page-hero ph-leaf">
          <Art name="hills-dark" className="hills" eager />
          <div className="wrap">
            <div className="ph-grid">
              <div className="ph-text">
                <p className="eyebrow"><Icon name="map" size={16} />{c.t('serpName')}</p>
                <h1 tabIndex={-1}>{d.t('title')}</h1>
                {d.te('title') ? <p className="ph-te te" lang="te">{d.te('title')}</p> : null}
                <p className={cx('lead')}>{d.t('lead')}</p>
              </div>
            </div>
          </div>
        </section>
        <div className="wrap dir-body">
          {ctx.sites.length > 0 ? (
            <ul className="dir-grid">
              {ctx.sites.map((s) => {
                const name = pick(ctx.locale, s.name_en, s.name_te);
                return (
                  <li key={s.code}>
                    <a className="dir-card" href={sitePath({ mode: 'path', code: s.code }, ctx.locale, 'home')} hrefLang={ctx.locale}>
                      <span className="brand-mark" aria-hidden="true">{c.t('markLabel')}</span>
                      <span className="dir-tx">
                        <span className="dir-name">DRDA {name}</span>
                        <span className="dir-sub">{c.t('brandSub')}</span>
                        <span className="dir-go">{d.t('visit', { district: name })} <Icon name="arrowRight" size={18} /></span>
                      </span>
                    </a>
                  </li>
                );
              })}
            </ul>
          ) : (
            <p className="pd-empty-line" role="status">{d.t('empty')}</p>
          )}
          <p className="src-note"><Icon name="info" size={16} /><span>{d.t('note')}</span></p>
          <p className="dir-lang"><a href={`/${other}`} lang={other} hrefLang={other}>{other === 'te' ? 'తెలుగు' : 'English'}</a></p>
        </div>
      </main>
    </div>
  );
}
