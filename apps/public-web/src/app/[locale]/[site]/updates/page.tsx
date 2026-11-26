import type { Metadata } from 'next';
import { formatDate } from '@serp/i18n';
import { Icon } from '@/components/icon';
import { JsonLd } from '@/components/json-ld';
import { Empty, PageHero, SecHead } from '@/components/site/bits';
import { NoticeItem } from '@/components/site/cards';
import { SiteShell } from '@/components/site/chrome';
import { cx } from '@/lib/cx';
import { groupPosts, NOTICE_KINDS, paragraphs, pick, todayIST } from '@/lib/content';
import { loadPosts } from '@/server/data';
import { texts } from '@/server/i18n';
import { breadcrumbLd, pageMetadata } from '@/server/meta';
import { siteFromParams, type SiteParams } from '@/server/page';
import { href } from '@/server/site';

export const revalidate = 300;

export async function generateMetadata(props: SiteParams): Promise<Metadata> {
  const ctx = await siteFromParams(props);
  return pageMetadata(ctx, 'updates', (await texts(ctx.locale, 'site.updates')).t('title'));
}

const KIND_ICON = { announcement: 'megaphone', tender: 'tender', news: 'news', event: 'calendar' } as const;

/**
 * Announcements, tenders, news and events (one section each, reachable from the menus by anchor), the archive of
 * closed notices (GIGW: items past their last date move there automatically) and published stories.
 */
export default async function UpdatesPage(props: SiteParams) {
  const ctx = await siteFromParams(props);
  const { locale } = ctx;
  const [u, c, nav, cm, h] = await Promise.all([
    texts(locale, 'site.updates'), texts(locale, 'site.chrome'), texts(locale, 'site.nav'), texts(locale, 'site.common'), texts(locale, 'site.home'),
  ]);
  const today = todayIST();
  const groups = groupPosts(await loadPosts(ctx.site.code), today);

  return (
    <SiteShell ctx={ctx} page="updates">
      <JsonLd data={breadcrumbLd(ctx, [{ name: nav.t('home'), page: 'home' }, { name: u.t('crumb'), page: 'updates' }])} />
      <PageHero
        crumbLabel={c.t('breadcrumb')}
        crumbs={[{ label: nav.t('home'), href: href(ctx, 'home') }, { label: u.t('crumb') }]}
        eyebrow={{ icon: 'megaphone', text: u.t('eyebrow') }}
        title={u.t('title')}
        te={u.te('title')}
        lead={u.t('lead')}
        tone="mango"
        side={
          <aside className="closing" aria-labelledby="cl-h" style={{ position: 'relative', top: 'auto' }}>
            <h2 id="cl-h" className="pd-cl-h"><Icon name="clock" size={18} />{h.t('closingSoon')}</h2>
            {groups.closingSoon.length > 0 ? (
              <ol>{groups.closingSoon.slice(0, 3).map((p) => <li key={p.id}><a href={`#${p.kind}`}><span className="cl-t">{pick(locale, p.title_en, p.title_te)}</span><span className="cl-m">{u.t(`kind1.${p.kind}`)}</span></a></li>)}</ol>
            ) : <p className="cl-note">{h.t('nothingClosing')}</p>}
          </aside>
        }
      />
      <div className="wrap upd-page" style={{ paddingBlock: '48px 88px' }}>
        <nav aria-label={u.t('jump')}>
          <ul className="upd-jump">
            {NOTICE_KINDS.map((k) => (
              <li key={k}><a className="fchip" href={`#${k}`}><Icon name={KIND_ICON[k]} size={18} />{u.t(`kinds.${k}`)} <span className="n">{groups.byKind[k].length}</span></a></li>
            ))}
            <li><a className="fchip" href="#ps-archive"><Icon name="archive" size={18} />{u.t('archive')} <span className="n">{groups.closed.length}</span></a></li>
            <li><a className="fchip" href="#ps-stories"><Icon name="quote" size={18} />{u.t('kinds.story')} <span className="n">{groups.stories.length}</span></a></li>
          </ul>
        </nav>
        {NOTICE_KINDS.map((k) => (
          <section className="upd-sec" id={k} key={k} aria-labelledby={`${k}-h`}>
            <h2 className="block-h" id={`${k}-h`} style={{ fontSize: '1.5rem' }}>{u.t(`kinds.${k}`)}</h2>
            {groups.byKind[k].length > 0 ? (
              <ul className="notice-list">{groups.byKind[k].map((p) => <NoticeItem key={p.id} ctx={ctx} post={p} today={today} />)}</ul>
            ) : <p className={cx('empty')}>{u.t('emptyKind', { kind: u.t(`kinds.${k}`) })}</p>}
          </section>
        ))}

        <section id="ps-archive" aria-labelledby="ar-h" className="upd-sec">
          <h2 className="block-h" id="ar-h" style={{ fontSize: '1.5rem' }}>{u.t('archive')}</h2>
          <details className="archive" open>
            <summary><span style={{ display: 'flex', alignItems: 'center', gap: 10 }}><Icon name="archive" size={20} />{u.t('archiveSummary')} <span className="count">{groups.closed.length}</span></span><Icon name="chevDown" size={20} /></summary>
            {groups.closed.length > 0 ? (
              <div className={cx('tbl-wrap')}>
                <table className="tbl">
                  <caption className={cx('sr-only')}>{u.t('archiveSummary')}</caption>
                  <thead><tr><th scope="col">{u.t('colType')}</th><th scope="col">{u.t('colTitle')}</th><th scope="col">{u.t('colPublished')}</th><th scope="col">{u.t('colClosed')}</th></tr></thead>
                  <tbody>
                    {groups.closed.map((p) => (
                      <tr key={p.id}>
                        <td className={cx('muted')}>{u.t(`kind1.${p.kind}`)}</td>
                        <th scope="row">{pick(locale, p.title_en, p.title_te)}</th>
                        <td className={cx('num')}>{p.issued_on ? formatDate(p.issued_on, locale) : '—'}</td>
                        <td className={cx('num')}><span className="closed"><Icon name="lock" size={12} />{p.last_date ? formatDate(p.last_date, locale) : '—'}</span></td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            ) : <p className={cx('empty')}>{u.t('archiveEmpty')}</p>}
          </details>
        </section>

        <section id="ps-stories" aria-labelledby="st-h" className="upd-sec">
          <SecHead id="st-h" eyebrow={{ icon: 'quote', text: u.t('kinds.story') }} title={u.t('kinds.story')} te={u.te('kinds.story')} />
          {groups.stories.length > 0 ? (
            <ul className="news-grid">
              {groups.stories.map((p) => (
                <li key={p.id}>
                  <article className="news-card">
                    <div className="nc-body">
                      <p className="nc-meta"><span className="nc-tag">{u.t('kind1.story')}</span>{p.issued_on ? <time dateTime={p.issued_on}>{formatDate(p.issued_on, locale)}</time> : null}</p>
                      <h3 className="nc-t">{pick(locale, p.title_en, p.title_te)}</h3>
                      {paragraphs(pick(locale, p.body_en, p.body_te)).map((x, i) => <p className="nc-x" key={i}>{x}</p>)}
                    </div>
                  </article>
                </li>
              ))}
            </ul>
          ) : <Empty icon="quote" title={u.t('storiesEmpty')}>{u.t('storiesEmptyBody')}</Empty>}
          <h3 className="block-h" style={{ fontSize: '1.25rem', marginTop: 32 }}>{u.t('storiesHow')}</h3>
          <ol className="how3 plain">
            {[1, 2, 3].map((n) => <li key={n}><h3>{u.t(`storiesStep${n}`)}</h3><p>{u.t(`storiesStep${n}d`)}</p></li>)}
          </ol>
          {groups.open.length + groups.closed.length + groups.stories.length === 0 ? <p className="note-line"><Icon name="info" size={16} />{cm.t('nothingYet')}</p> : null}
        </section>
      </div>
    </SiteShell>
  );
}
