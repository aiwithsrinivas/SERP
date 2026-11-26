import { Fragment } from 'react';
import { journeyGeometry } from '@/art/journey.generated';
import { Icon, type IconName } from '@/components/icon';
import { cx } from '@/lib/cx';
import type { SitePage } from '@/lib/site-routing';
import { texts } from '@/server/i18n';
import { href, type SiteContext } from '@/server/site';
import { Eyebrow, Note, TeLine } from './bits';
import { JourneyClient } from './journey-client';

/**
 * The six steps from SHG member to entrepreneur: the same, state-wide guidance for every district (configuration of
 * the approved design, PD_JOURNEY), worded without figures or promises the DRDA has not confirmed.
 */
const STEPS: { who: IconName[]; link: [SitePage, string?] }[] = [
  { who: ['users', 'headset'], link: ['about', 'ps-drda'] },
  { who: ['headset', 'bank'], link: ['schemes'] },
  { who: ['headset', 'briefcase'], link: ['contact', 'ps-mandal'] },
  { who: ['cap', 'headset'], link: ['contact'] },
  { who: ['users', 'briefcase', 'bank'], link: ['start-a-business', 'ps-compare'] },
  { who: ['store', 'sprout'], link: ['livelihoods'] },
];

export async function Journey({ ctx }: { ctx: SiteContext }) {
  const j = await texts(ctx.locale, 'site.journey');
  const cm = await texts(ctx.locale, 'site.common');
  const step = (n: number, key: string) => j.t(`steps.${n}.${key}`);
  const total = STEPS.length;

  const body = (n: number, sfx: string) => {
    const s = STEPS[n - 1];
    if (!s) return null;
    const get = [1, 2, 3].map((k) => step(n, `get${k}`));
    const who = s.who.map((icon, k) => ({ icon, name: step(n, `who${k + 1}`), desc: step(n, `who${k + 1}d`) }));
    return (
      <Fragment key={`${sfx}${n}`}>
        <div className="jd-head">
          <span className="jd-num" aria-hidden="true">0{n}</span>
          <div>
            <p className="jd-step">{cm.t('step', { n, total })}</p>
            <h3 id={`jd${sfx}${n}-h`}>{step(n, 'title')}</h3>
            <TeLine te={j.te(`steps.${n}.title`)} className="jd-te" />
          </div>
        </div>
        <p className="jd-sum">{step(n, 'sum')}</p>
        <div className="jd-cols">
          <div className="jd-col">
            <h4><Icon name="spark" size={18} />{j.t('whatYouGet')}</h4>
            <ul className="ticks">{get.map((g) => <li key={g}><Icon name="check" size={16} /><span>{g}</span></li>)}</ul>
          </div>
          <div className="jd-col">
            <h4><Icon name="users" size={18} />{j.t('whoHelps')}</h4>
            <ul className="people">
              {who.map((w) => (
                <li key={w.name}>
                  <span className="pp-ic"><Icon name={w.icon} size={18} /></span>
                  <span><span className="pp-n">{w.name}</span><span className="pp-d">{w.desc}</span></span>
                </li>
              ))}
            </ul>
          </div>
          <div className="jd-col">
            <h4><Icon name="pin" size={18} />{j.t('whereApply')}</h4>
            <p className="jd-where">{step(n, 'where')}</p>
            <a className={cx('btn btn-forest')} href={href(ctx, s.link[0], s.link[1])}>{step(n, 'link')}<Icon name="arrowRight" size={18} /></a>
          </div>
        </div>
      </Fragment>
    );
  };

  const intro = (
    <div className="jr-intro">
      <div className="wrap">
        <div className="jr-intro-in">
          <Eyebrow icon="route">{j.t('eyebrow')}</Eyebrow>
          <h2 id="jr-h">{j.t('title')}</h2>
          <TeLine te={j.te('title')} />
          <p className="sec-lead">{j.t('lead')}</p>
        </div>
      </div>
    </div>
  );

  const readAll = (
    <>
      <details className="jr-text">
        <summary><Icon name="list" size={18} />{j.t('readAll')}</summary>
        <ol>
          {STEPS.map((_, i) => {
            const n = i + 1;
            return (
              <li key={n}>
                <strong>{step(n, 'title')}.</strong> {step(n, 'sum')} <em>{j.t('whatYouGet')}:</em> {[1, 2, 3].map((k) => step(n, `get${k}`)).join('; ')}.{' '}
                <em>{j.t('whoHelps')}:</em> {STEPS[i]?.who.map((_, k) => step(n, `who${k + 1}`)).join(', ')}. <em>{j.t('whereApply')}:</em> {step(n, 'where')}
              </li>
            );
          })}
        </ol>
      </details>
      <Note>{j.t('note')}</Note>
    </>
  );

  return (
    <JourneyClient
      intro={intro}
      aspect={journeyGeometry.aspect}
      youWidth={journeyGeometry.youWidth}
      stops={STEPS.map((_, i) => ({
        title: step(i + 1, 'title'),
        sum: step(i + 1, 'sum'),
        short: step(i + 1, 'short'),
        pos: journeyGeometry.stops[i] ?? { l: '0%', t: '0%', w: '0%', h: '0%' },
        you: journeyGeometry.you[i] ?? { x: '0%', y: '0%' },
      }))}
      bodies={STEPS.map((_, i) => body(i + 1, ''))}
      bodiesPhone={STEPS.map((_, i) => body(i + 1, 'm'))}
      readAll={readAll}
      labels={{
        stepsLabel: j.t('stepsLabel'),
        stepOf: STEPS.map((_, i) => cm.t('step', { n: i + 1, total })),
        previous: j.t('previous'),
        previousStep: j.t('previousStep'),
        next: j.t('next'),
        lastStep: j.t('lastStep'),
      }}
      icons={{
        check: <Icon name="check" size={14} className="ok" />,
        left: <Icon name="arrowLeft" size={18} />,
        right: <Icon name="arrowRight" size={18} />,
      }}
    />
  );
}
