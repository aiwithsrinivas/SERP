'use client';

import { useEffect, useState } from 'react';

/**
 * The only browser JavaScript of the site chrome (kept tiny for the home-page budget of 150 KB, PUBLIC_WEBSITE_SITEMAP
 * §5). Menus already open on hover and keyboard focus through CSS; this adds the caret buttons (aria-expanded,
 * Escape closes and returns focus) and the phone menu. Nothing is sent anywhere and no cookie is written.
 */
export function NavBehaviour() {
  useEffect(() => {
    const root = document.getElementById('pd-root');
    if (!root) return;
    const menuButton = root.querySelector<HTMLButtonElement>('[data-pd-menu]');
    const closeMenus = (except?: Element | null) => {
      for (const li of root.querySelectorAll('.pd-nav-item.is-open')) {
        if (li === except) continue;
        li.classList.remove('is-open');
        li.querySelector('.nav-caret')?.setAttribute('aria-expanded', 'false');
      }
    };
    const mBar = root.querySelector<HTMLElement>('.m-bar');
    // The phone menu opens directly under the Menu bar wherever that bar is (it only sticks to the top after the
    // header has scrolled away), so the bar never covers the menu. Divided by the A− A A+ zoom of the root.
    const placePanel = () => {
      const zoom = Number(root.style.zoom) || 1;
      const bottom = mBar?.getBoundingClientRect().bottom ?? 56;
      root.style.setProperty('--pd-nav-top', `${Math.max(0, Math.round(bottom / zoom))}px`);
    };
    const setPhoneMenu = (open: boolean) => {
      if (open) placePanel();
      root.classList.toggle('nav-open', open);
      document.documentElement.classList.toggle('pd-lock', open);
      menuButton?.setAttribute('aria-expanded', String(open));
    };
    const onResize = () => {
      if (!root.classList.contains('nav-open')) return;
      if (mBar && getComputedStyle(mBar).display === 'none') setPhoneMenu(false); // back to the desktop layout
      else placePanel();
    };
    const onClick = (event: MouseEvent) => {
      const target = event.target as Element | null;
      const caret = target?.closest('.nav-caret');
      if (caret) {
        const li = caret.closest('.pd-nav-item');
        const open = !li?.classList.contains('is-open');
        closeMenus(li);
        li?.classList.toggle('is-open', open);
        caret.setAttribute('aria-expanded', String(open));
        return;
      }
      if (target?.closest('[data-pd-menu]')) {
        setPhoneMenu(!root.classList.contains('nav-open'));
        return;
      }
      if (!target?.closest('.pd-nav-item')) closeMenus();
    };
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== 'Escape') return;
      const open = root.querySelector('.pd-nav-item.is-open');
      if (open) {
        closeMenus();
        open.querySelector<HTMLButtonElement>('.nav-caret')?.focus();
      } else if (root.classList.contains('nav-open')) {
        setPhoneMenu(false);
        menuButton?.focus();
      }
    };
    document.addEventListener('click', onClick);
    document.addEventListener('keydown', onKey);
    window.addEventListener('resize', onResize);
    return () => {
      document.removeEventListener('click', onClick);
      document.removeEventListener('keydown', onKey);
      window.removeEventListener('resize', onResize);
      document.documentElement.classList.remove('pd-lock');
    };
  }, []);
  return null;
}

const SIZES = [0.9, 1, 1.15] as const;
const STORE = 'pd-text-size';

/** A− A A+ (GIGW). The choice stays in this browser only (localStorage), never in a cookie. */
export function TextSize({ label, names }: { label: string; names: readonly [string, string, string] }) {
  const [size, setSize] = useState<number>(1);
  useEffect(() => {
    try {
      const saved = Number(window.localStorage.getItem(STORE));
      if (SIZES.includes(saved as (typeof SIZES)[number])) setSize(saved);
    } catch {
      // Storage may be blocked; the default size applies.
    }
  }, []);
  useEffect(() => {
    const root = document.getElementById('pd-root');
    if (root) root.style.zoom = size === 1 ? '' : String(size);
    try {
      if (size === 1) window.localStorage.removeItem(STORE);
      else window.localStorage.setItem(STORE, String(size));
    } catch {
      // ignore
    }
  }, [size]);
  return (
    <div className="pd-seg" role="group" aria-label={label}>
      {SIZES.map((s, i) => (
        <button key={s} type="button" aria-pressed={size === s} onClick={() => setSize(s)}>
          A{i === 0 ? <span aria-hidden="true">−</span> : i === 2 ? <span aria-hidden="true">+</span> : null}
          <span className="pd-sr-only"> {names[i]}</span>
        </button>
      ))}
    </div>
  );
}
