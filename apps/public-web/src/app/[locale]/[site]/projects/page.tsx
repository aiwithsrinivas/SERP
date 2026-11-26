import type { Metadata } from 'next';
import { Fragment } from 'react';
import { JsonLd } from '@/components/json-ld';
import { Empty, PageHero } from '@/components/site/bits';
import { districtName, SiteShell } from '@/components/site/chrome';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams, type SiteParams } from '@/server/page';
import { href } from '@/server/site';

export const revalidate = 300;

export async function generateMetadata(props: SiteParams): Promise<Metadata> {
  const ctx = await siteFromParams(props);
  return pageMetadata(ctx, 'projects', (await texts(ctx.locale, 'site.projects')).t('title'));
}

const STAGES = ['approved', 'getting', 'building', 'ready', 'working'] as const;

/**
 * Projects in words, never amounts (PUBLIC_WEBSITE_SITEMAP §1). The project spine (proj, ADR-17) is not built yet, so
 * there is nothing a district can mark public: the page shows the stage key and an honest empty state.
 */
export default async function ProjectsPage(props: SiteParams) {
  const ctx = await siteFromParams(props);
  const { locale } = ctx;
  const [p, c, nav] = await Promise.all([texts(locale, 'site.projects'), texts(locale, 'site.chrome'), texts(locale, 'site.nav')]);
  return (
    <SiteShell ctx={ctx} page="projects">
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: p.t('crumb'), page: 'projects' }])} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: p.t('crumb') }]}
        eyebrow={{ icon: 'building', text: p.t('eyebrow') }}
        title={p.t('title')}
        te={p.te('title')}
        lead={p.t('lead')}
        art="st4"
        tone="river"
      />
      <div className="wrap" style={{ paddingBlock: '44px 88px' }}>
        <p className="stage-key" aria-label={p.t('stagesLabel')}>
          {STAGES.map((s, i) => (
            <Fragment key={s}><b>{p.t(`stages.${s}`)}</b>{i < STAGES.length - 1 ? <span className="arrow" aria-hidden="true">→</span> : null}</Fragment>
          ))}
        </p>
        <div style={{ marginTop: 28 }}>
          <Empty icon="building" title={p.t('emptyTitle')}>{p.t('emptyBody', { district: districtName(ctx) })}</Empty>
        </div>
      </div>
    </SiteShell>
  );
}
