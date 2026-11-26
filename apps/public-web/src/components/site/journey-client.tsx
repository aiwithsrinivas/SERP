'use client';

import { useCallback, useEffect, useRef, useState, type CSSProperties, type KeyboardEvent, type ReactNode } from 'react';

export interface JourneyStop {
  title: string;
  sum: string;
  short: string;
  pos: { l: string; t: string; w: string; h: string };
  you: { x: string; y: string };
}

export interface JourneyLabels {
  stepsLabel: string;
  stepOf: string[];
  previous: string;
  previousStep: string;
  next: string;
  lastStep: string;
}

/**
 * The terraces journey (PUBLIC_WEBSITE_SITEMAP §2.2): choose a step with click, tap, arrow keys, Home or End; the
 * "You" figure moves to it and the panel underneath shows what you get, who helps and where to apply. All text and
 * icons are rendered on the server and passed in; this component only switches the visible step.
 */
export function JourneyClient({ intro, stops, bodies, bodiesPhone, readAll, labels, icons, aspect, youWidth }: {
  intro: ReactNode;
  stops: JourneyStop[];
  bodies: ReactNode[];
  bodiesPhone: ReactNode[];
  readAll: ReactNode;
  labels: JourneyLabels;
  icons: { check: ReactNode; left: ReactNode; right: ReactNode };
  aspect: string;
  youWidth: string;
}) {
  const [cur, setCur] = useState(1);
  const [hop, setHop] = useState(false);
  const buttons = useRef<(HTMLButtonElement | null)[]>([]);
  const total = stops.length;

  const go = useCallback((n: number, focus = false) => {
    const next = Math.min(total, Math.max(1, n));
    setCur(next);
    setHop(true);
    if (focus) buttons.current[next - 1]?.focus();
  }, [total]);

  useEffect(() => {
    if (!hop) return;
    const t = window.setTimeout(() => setHop(false), 800);
    return () => window.clearTimeout(t);
  }, [hop, cur]);

  const onKey = (event: KeyboardEvent<HTMLButtonElement>, n: number) => {
    const map: Record<string, number> = { ArrowRight: n + 1, ArrowDown: n + 1, ArrowLeft: n - 1, ArrowUp: n - 1, Home: 1, End: total };
    const target = map[event.key];
    if (target !== undefined) {
      event.preventDefault();
      go(target, true);
    }
  };

  const foot = (n: number) => (
    <div className="jd-foot">
      <button className="jd-nav" type="button" onClick={() => go(n - 1)} disabled={n === 1}>
        {icons.left}<span>{labels.previous}<span className="hide-sm"> {labels.previousStep}</span></span>
      </button>
      <div className="jd-meter" aria-hidden="true">{stops.map((_, k) => <span key={k} className={k < n ? 'on' : ''} />)}</div>
      <button className="jd-nav jd-next" type="button" onClick={() => go(n + 1)} disabled={n === total}>
        <span>{n === total ? labels.lastStep : <>{labels.next}<span className="hide-sm">: {stops[n]?.short}</span></>}</span>{icons.right}
      </button>
    </div>
  );

  const you = stops[cur - 1]?.you ?? { x: '0%', y: '0%' };
  return (
    <section className="journey" id="ps-journey" aria-labelledby="jr-h">
      <div className="jr-stage">
        {intro}
        <div className="jr-scene">
          <div className="jr-canvas" style={{ '--ar': aspect } as CSSProperties}>
            <img className="jr-svg" src="/art/terraces.svg" width={1440} height={780} alt="" aria-hidden="true" loading="lazy" decoding="async" />
            <div className={`jr-you${hop ? ' is-hop' : ''}`} aria-hidden="true" style={{ '--yx': you.x, '--yy': you.y, '--yw': youWidth } as CSSProperties}>
              <img className="jr-you-svg" src="/art/you.svg" width={60} height={104} alt="" loading="lazy" decoding="async" />
              <span className="jr-you-tag">You <span className="te" lang="te">మీరు</span></span>
            </div>
          </div>
          <ol className="jr-stops" aria-label={labels.stepsLabel} style={{ '--prog': `${(cur - 1) * 129}px` } as CSSProperties}>
            {stops.map((s, i) => {
              const n = i + 1;
              const state = n === cur ? ' is-active' : n < cur ? ' is-done' : '';
              return (
                <li key={n} className={`jr-stop${state}`} data-step={n} style={{ '--l': s.pos.l, '--t': s.pos.t, '--w': s.pos.w, '--h': s.pos.h } as CSSProperties}>
                  <button
                    ref={(el) => { buttons.current[i] = el; }}
                    className="jr-btn"
                    type="button"
                    aria-pressed={n === cur}
                    tabIndex={n === cur ? 0 : -1}
                    aria-controls="jr-panel"
                    onClick={() => go(n)}
                    onKeyDown={(e) => onKey(e, n)}
                  >
                    <span className="jr-mini" aria-hidden="true">
                      <img src={`/art/terrace-mini-${n}.svg`} width={244} height={284} alt="" loading="lazy" decoding="async" />
                      <span className="jr-you-m">You · మీరు</span>
                    </span>
                    <span className="jr-pill">
                      <span className="jr-num" aria-hidden="true"><span className="n">{n}</span>{icons.check}</span>
                      <span className="jr-lbl"><span className="pd-sr-only">{labels.stepOf[i]}: </span>{s.title}<span className="jr-sum-m">{s.sum}</span></span>
                    </span>
                  </button>
                  {n === cur ? (
                    <div className="jr-panel jr-panel-m">
                      <article className="jr-detail" data-step={n} aria-labelledby={`jdm${n}-h`}>{bodiesPhone[i]}{foot(n)}</article>
                    </div>
                  ) : null}
                </li>
              );
            })}
          </ol>
        </div>
      </div>
      <div className="wrap jr-below">
        <div className="jr-panel" id="jr-panel" aria-live="polite">
          <article className="jr-detail" data-step={cur} aria-labelledby={`jd${cur}-h`}>{bodies[cur - 1]}{foot(cur)}</article>
        </div>
        {readAll}
      </div>
    </section>
  );
}
