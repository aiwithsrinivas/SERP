import type { ReactNode } from 'react';
import { Art, type ArtName } from '@/components/art';
import { Icon, type IconName } from '@/components/icon';
import { cx } from '@/lib/cx';

/** Telugu second line (English view only; `te` is undefined in the Telugu view). */
export function TeLine({ te, className = 'sec-te', as: Tag = 'p' }: { te?: string; className?: string; as?: 'p' | 'span' }) {
  if (!te) return null;
  return <Tag className={cx(className, !/(^|\s)te(\s|$)/.test(className) && 'te')} lang="te">{te}</Tag>;
}

export function Eyebrow({ icon, children, light = false }: { icon: IconName; children: ReactNode; light?: boolean }) {
  return <p className={cx('eyebrow', light && 'eb-light')}><Icon name={icon} size={16} />{children}</p>;
}

/** "Coming soon" / "DRDA to confirm" / "Template text" label (the design's badge-sample). */
export function Badge({ children }: { children: ReactNode }) {
  return <span className="badge-sample">{children}</span>;
}

/** Source and status notes ("Sources. …", "DRDA to confirm"). */
export function Note({ children, icon = 'info' }: { children: ReactNode; icon?: IconName }) {
  return <p className="src-note"><Icon name={icon} size={16} /><span>{children}</span></p>;
}

/** Designed empty state, shown while nothing of the kind is published. */
export function Empty({ icon, title, children, links }: { icon: IconName; title: string; children: ReactNode; links?: ReactNode }) {
  return (
    <div className="pd-empty" role="status">
      <span className="ic-tile"><Icon name={icon} size={26} /></span>
      <div>
        <h3>{title}</h3>
        <p>{children}</p>
        {links ? <div className="pd-links">{links}</div> : null}
      </div>
    </div>
  );
}

export function More({ href, children, external = false }: { href: string; children: ReactNode; external?: boolean }) {
  return (
    <a className="more" href={href} {...(external ? { target: '_blank', rel: 'noopener noreferrer' } : {})}>
      {children} <Icon name={external ? 'external' : 'arrowRight'} size={18} />
    </a>
  );
}

export function SecHead({ id, eyebrow, title, te, lead, link }: {
  id: string;
  eyebrow?: { icon: IconName; text: string };
  title: string;
  te?: string;
  lead?: ReactNode;
  link?: { href: string; label: string };
}) {
  return (
    <div className="sec-head">
      <div>
        {eyebrow ? <Eyebrow icon={eyebrow.icon}>{eyebrow.text}</Eyebrow> : null}
        <h2 id={id}>{title}</h2>
        <TeLine te={te} />
        {lead ? <p className="sec-lead">{lead}</p> : null}
      </div>
      {link ? <More href={link.href}>{link.label}</More> : null}
    </div>
  );
}

export interface Crumb {
  label: string;
  href?: string;
}

/** The inner-page hero of the approved design: breadcrumb, eyebrow, the page's only h1, Telugu line, lead, art. */
export function PageHero({ crumbs, crumbLabel, eyebrow, title, te, lead, art, side, actions, tone = 'leaf' }: {
  crumbs: Crumb[];
  crumbLabel: string;
  eyebrow: { icon: IconName; text: string };
  title: string;
  te?: string;
  lead?: ReactNode;
  art?: ArtName;
  side?: ReactNode;
  actions?: ReactNode;
  tone?: string;
}) {
  return (
    <section className={`page-hero ph-${tone}`}>
      <Art name="hills-dark" className="hills" eager />
      <div className="wrap">
        <nav className={cx('crumbs')} aria-label={crumbLabel}>
          <ol>
            {crumbs.map((c, i) =>
              i === crumbs.length - 1 || !c.href ? (
                <li key={c.label} aria-current="page">{c.label}</li>
              ) : (
                <li key={c.label}><a href={c.href}>{c.label}</a><Icon name="chevRight" size={14} /></li>
              ),
            )}
          </ol>
        </nav>
        <div className="ph-grid">
          <div className="ph-text">
            <Eyebrow icon={eyebrow.icon}>{eyebrow.text}</Eyebrow>
            <h1 tabIndex={-1}>{title}</h1>
            <TeLine te={te} className="ph-te" />
            {lead ? <p className={cx('lead')}>{lead}</p> : null}
            {actions}
          </div>
          {art ? (
            <div className="ph-art" aria-hidden="true"><span className="ph-disc" /><Art name={art} eager /></div>
          ) : side ?? null}
        </div>
      </div>
    </section>
  );
}

/** Key facts on the right of a page hero (ph-facts). */
export function HeroFacts({ facts }: { facts: { icon: IconName; title: string; text?: string }[] }) {
  return (
    <div className="ph-facts">
      {facts.map((f) => (
        <div className="ph-fact" key={f.title}>
          <span className="ic-tile"><Icon name={f.icon} size={22} /></span>
          <span><strong>{f.title}</strong>{f.text ? <span>{f.text}</span> : null}</span>
        </div>
      ))}
    </div>
  );
}

/** Plain-text paragraphs (no HTML is ever rendered from content). */
export function Prose({ paragraphs, children }: { paragraphs?: string[]; children?: ReactNode }) {
  return <div className="prose">{paragraphs?.map((p, i) => <p key={i}>{p}</p>)}{children}</div>;
}

/** Inner-page body with the "On this page" list and the Call card (long pages). */
export function WithToc({ title, items, help, children }: {
  title: string;
  items: { id: string; label: string }[];
  help: { title: string; body: string; call: string; tel: string | null };
  children: ReactNode;
}) {
  return (
    <div className="wrap with-toc">
      <aside className="toc" aria-labelledby="toc-h">
        <p className="toc-h" id="toc-h">{title}</p>
        <ol>{items.map((i) => <li key={i.id}><a href={`#ps-${i.id}`}>{i.label}</a></li>)}</ol>
        {help.tel ? (
          <div className="toc-cta">
            <p><strong>{help.title}</strong>{help.body}</p>
            <a className={cx('btn btn-mango btn-sm')} href={`tel:${help.tel}`}><Icon name="phone" size={16} />{help.call}</a>
          </div>
        ) : null}
      </aside>
      <div className="toc-body">{children}</div>
    </div>
  );
}

export function ContentSec({ id, title, te, lead, children }: { id: string; title: string; te?: string; lead?: ReactNode; children: ReactNode }) {
  return (
    <section className="content-sec" id={`ps-${id}`} aria-labelledby={`${id}-h`}>
      <h2 id={`${id}-h`}>{title}</h2>
      <TeLine te={te} />
      {lead ? <p className="sec-lead">{lead}</p> : null}
      {children}
    </section>
  );
}
