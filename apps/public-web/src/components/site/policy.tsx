import { formatDate } from '@serp/i18n';
import type { ReactNode } from 'react';
import { JsonLd } from '@/components/json-ld';
import { Badge, Note, PageHero } from '@/components/site/bits';
import { districtName, SiteShell } from '@/components/site/chrome';
import { cx } from '@/lib/cx';
import { paragraphs, pick } from '@/lib/content';
import type { PageSlug } from '@/lib/site-routing';
import { loadPage } from '@/server/data';
import { texts, type Texts } from '@/server/i18n';
import { breadcrumbLd } from '@/server/meta';
import { href, type SiteContext } from '@/server/site';

/** The GIGW pages (PUBLIC_WEBSITE_SITEMAP §1 footer; GOVERNMENT_COMPLIANCE §1). */
export type PolicySlug = Extract<PageSlug, 'accessibility' | 'privacy' | 'terms' | 'hyperlink-policy' | 'copyright' | 'help' | 'screen-reader-access'>;
export const POLICY_KEY: Record<PolicySlug, string> = {
  accessibility: 'accessibility', privacy: 'privacy', terms: 'terms', 'hyperlink-policy': 'hyperlink', copyright: 'copyright',
  help: 'help', 'screen-reader-access': 'screenReader',
};

/** The platform template of each policy page (factual statements about how this site works, awaiting DRDA approval). */
function template(slug: PolicySlug, t: Texts, district: string): ReactNode {
  const p = (k: string) => <p key={k}>{t.t(k, { district })}</p>;
  const h = (k: string) => <h2 key={k}>{t.t(k)}</h2>;
  switch (slug) {
    case 'accessibility':
      return <>{p('p1')}{h('h2')}<ul>{['l1', 'l2', 'l3', 'l4', 'l5'].map((k) => <li key={k}>{t.t(k)}</li>)}</ul>{h('h3')}{p('p3')}{h('h4')}{p('p4')}</>;
    case 'privacy':
      return <>{p('p1')}{p('p2')}{p('p3')}{p('p4')}</>;
    case 'terms':
      return <>{p('p1')}{p('p2')}{p('p3')}{p('p4')}{p('p5')}</>;
    case 'hyperlink-policy':
      return <>{h('h1')}{p('p1')}{h('h2')}{p('p2')}</>;
    case 'copyright':
      return <>{p('p1')}{p('p2')}{p('p3')}</>;
    case 'help':
      return <>{['1', '2', '3', '4', '5'].map((n) => <div key={n}>{h(`h${n}`)}{p(`p${n}`)}</div>)}</>;
    case 'screen-reader-access':
      return (
        <>
          <table className="policy-table">
            <caption className={cx('sr-only')}>{t.t('title')}</caption>
            <thead><tr><th scope="col">{t.t('colName')}</th><th scope="col">{t.t('colType')}</th></tr></thead>
            <tbody>
              {['nvda', 'jaws', 'voiceover', 'talkback', 'narrator'].map((k) => <tr key={k}><th scope="row" lang="en">{t.t(k)}</th><td>{t.t(`${k}T`)}</td></tr>)}
            </tbody>
          </table>
          <p>{t.t('note')}</p>
        </>
      );
  }
}

export async function policyTitle(ctx: SiteContext, slug: PolicySlug): Promise<string> {
  const page = await loadPage(ctx.site.code, 'policy', slug);
  if (page) return pick(ctx.locale, page.title_en, page.title_te);
  return (await texts(ctx.locale, `site.policy.${POLICY_KEY[slug]}`)).t('title');
}

/** A published content.pages row (kind policy) replaces the template; until then the template shows, labelled. */
export async function PolicyPage({ ctx, slug }: { ctx: SiteContext; slug: PolicySlug }) {
  const { locale } = ctx;
  const [t, pol, c, nav, f, cm] = await Promise.all([
    texts(locale, `site.policy.${POLICY_KEY[slug]}`), texts(locale, 'site.policy'), texts(locale, 'site.chrome'), texts(locale, 'site.nav'),
    texts(locale, 'site.footer'), texts(locale, 'site.common'),
  ]);
  const page = await loadPage(ctx.site.code, 'policy', slug);
  const district = districtName(ctx);
  const title = page ? pick(locale, page.title_en, page.title_te) : t.t('title');
  return (
    <SiteShell ctx={ctx} page={slug}>
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: title, page: slug }])} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: title }]}
        eyebrow={{ icon: slug === 'help' ? 'question' : slug === 'screen-reader-access' || slug === 'accessibility' ? 'access' : 'shield', text: f.t('policies') }}
        title={title}
        te={page ? (locale === 'en' && page.title_te ? page.title_te : undefined) : t.te('title')}
        lead={page ? pick(locale, page.summary_en, page.summary_te) || undefined : t.t('lead')}
      />
      <div className="wrap policy-body">
        {page ? (
          <>
            {paragraphs(pick(locale, page.body_en, page.body_te)).map((x, i) => <p key={i}>{x}</p>)}
            <p className="page-updated">{cm.t('pageUpdated', { date: formatDate(page.updated_at, locale) })}</p>
          </>
        ) : (
          <>
            <p><Badge>{cm.t('template')}</Badge></p>
            {template(slug, t, district)}
            <Note>{pol.t('templateNote', { district })}</Note>
          </>
        )}
      </div>
    </SiteShell>
  );
}
