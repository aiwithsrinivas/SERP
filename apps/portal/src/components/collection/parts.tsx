import Link from 'next/link';
import type { ReactNode } from 'react';

/**
 * Building blocks of collection cards and group summaries. Plain server components (no hooks), so a screen renders each
 * card on the server with its links, trust badges and permission-checked actions, and hands it to <Collection>.
 * Classes are prefixed `col-` (collection.css). Bars are decorative (aria-hidden): every number is also text.
 */

export type Tone = 'ok' | 'warn' | 'bad' | 'info' | 'ref' | 'muted';

/** A compact card: title (link), chips, meta line, key number, slim progress bar, footer and actions. */
export function ColCard({ title, href, titleNote, lang, chips, meta, value, valueNote, progress, footer, actions, testId, data, tone }: {
  title: string;
  href?: string | null;
  /** A second line under the title (e.g. the English name when the screen is in Telugu). */
  titleNote?: string | null;
  lang?: string;
  chips?: ReactNode;
  meta?: ReactNode;
  value?: ReactNode;
  valueNote?: ReactNode;
  progress?: { pct: number | null; label: string; tone?: Tone } | null;
  footer?: ReactNode;
  actions?: ReactNode;
  testId?: string;
  data?: Record<string, string | number | boolean | null | undefined>;
  tone?: Tone;
}) {
  const attrs = Object.fromEntries(Object.entries(data ?? {}).filter(([, v]) => v !== null && v !== undefined).map(([k, v]) => [`data-${k}`, String(v)]));
  return (
    <article className="col-card" data-testid={testId} data-tone={tone} {...attrs}>
      <div className="col-card-top">
        <p className="col-card-title">
          {href ? <Link href={href} className="col-card-link">{title}</Link> : title}
          {titleNote ? <span className="col-card-note" lang={lang}>{titleNote}</span> : null}
        </p>
        {chips ? <div className="col-card-chips">{chips}</div> : null}
      </div>
      {meta ? <div className="col-card-meta">{meta}</div> : null}
      {value !== undefined && value !== null ? (
        <p className="col-card-value">
          <span className="tabular">{value}</span>
          {valueNote ? <span className="col-card-valuenote">{valueNote}</span> : null}
        </p>
      ) : null}
      {progress ? <ColProgress pct={progress.pct} label={progress.label} tone={progress.tone} /> : null}
      {footer ? <div className="col-card-foot">{footer}</div> : null}
      {actions ? <div className="col-card-actions">{actions}</div> : null}
    </article>
  );
}

/** Slim progress bar with its percentage as text (the bar is decorative). */
export function ColProgress({ pct, label, tone }: { pct: number | null; label: string; tone?: Tone | undefined }) {
  const width = pct === null || !Number.isFinite(pct) ? 0 : Math.max(0, Math.min(100, pct));
  return (
    <div className="col-progress">
      <span className="col-progress-track" aria-hidden="true"><i style={{ width: `${width}%` }} data-tone={tone} /></span>
      <span className="col-progress-label tabular">{label}</span>
    </div>
  );
}

/** A small status chip; the text always says the state (colour is never the only cue, WCAG 1.4.1). */
export function ColChip({ children, tone = 'muted', testId }: { children: ReactNode; tone?: Tone; testId?: string }) {
  return <span className="col-tag" data-tone={tone} data-testid={testId}>{children}</span>;
}

/** A card action: a link styled as a compact button. */
export function ColAction({ href, children, primary = false, testId, label }: {
  href: string; children: ReactNode; primary?: boolean; testId?: string; label?: string;
}) {
  return (
    <Link href={href} className={primary ? 'col-act col-act-primary' : 'col-act'} data-testid={testId} aria-label={label}>
      {children}
    </Link>
  );
}

/**
 * A group summary: counts by state as one stacked bar plus a text legend. Counts of items, never a sum of values with
 * different units (OPEN_DECISIONS #87).
 */
export function ColDistribution({ parts, label }: { parts: { label: string; n: number; tone: Tone }[]; label: string }) {
  const total = parts.reduce((a, p) => a + p.n, 0);
  return (
    <div className="col-dist" aria-label={label} role="group">
      <span className="col-dist-bar" aria-hidden="true">
        {total > 0 ? parts.filter((p) => p.n > 0).map((p) => <i key={p.label} data-tone={p.tone} style={{ width: `${(p.n / total) * 100}%` }} />) : null}
      </span>
      <span className="col-dist-legend">
        {parts.filter((p) => p.n > 0).map((p) => (
          <span key={p.label} className="col-dist-item"><span className="col-dot" data-tone={p.tone} aria-hidden="true" />{p.label} <b className="tabular">{p.n}</b></span>
        ))}
      </span>
    </div>
  );
}

/** Quick stats for the toolbar: label + number pairs. */
export function ColStats({ items }: { items: { label: string; value: ReactNode; testId?: string }[] }) {
  return (
    <dl className="col-statlist">
      {items.map((i) => (
        <div key={i.label} className="col-stat" data-testid={i.testId}>
          <dt>{i.label}</dt>
          <dd className="tabular">{i.value}</dd>
        </div>
      ))}
    </dl>
  );
}

/** A label: value line inside a card. */
export function ColFact({ label, children }: { label: string; children: ReactNode }) {
  return <span className="col-fact"><span className="col-fact-l">{label}</span> <span className="col-fact-v">{children}</span></span>;
}
