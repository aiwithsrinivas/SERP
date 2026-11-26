'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useCallback, useEffect, useRef, useState, useTransition, type ReactNode } from 'react';
import { activeItemId, type IconName } from '@serp/module-sdk';
import { setSidebarAction } from '@/app/actions/preferences';
import { signOutAction } from '@/app/actions/session';
import { Icon } from '@/components/icon';

export interface ShellItem { id: string; label: string; icon: IconName; href: string; fullHref: string }
export interface ShellGroup { key: string; label: string; items: ShellItem[] }

export interface ShellProps {
  districtCode: string;
  districtName: string;
  districtInitials: string;
  roles: string[];
  districts: { code: string; name: string }[];
  groups: ShellGroup[];
  home: ShellItem | null;
  tabs: ShellItem[];
  user: { name: string; email: string; initials: string };
  rail: boolean;
  labels: Record<
    'primary' | 'collapse' | 'expand' | 'openMenu' | 'closeMenu' | 'menu' | 'home' | 'tabs' | 'switcher' | 'switchDistrict'
    | 'yourDistricts' | 'account' | 'signOut' | 'viewing' | 'tools' | 'brand' | 'brandSub' | 'brandMark',
    string
  > & { toggleGroup: Record<string, string> };
  tools: ReactNode;
  children: ReactNode;
}

/**
 * Portal shell (DESIGN_DIRECTION §5.1–5.1.1): permission-filtered sidebar from module manifests (expanded 264 px /
 * rail 72 px, remembered per user), top bar, district & role card, phone drawer (≤ 760 px) and bottom tabs.
 * The tree arrives already filtered on the server; this component only renders and handles interaction.
 */
export function ShellClient(props: ShellProps) {
  const { labels } = props;
  const pathname = usePathname();
  const base = `/d/${props.districtCode}`;
  const sub = pathname.startsWith(base) ? pathname.slice(base.length) : pathname;
  const active = activeItemId(props.groups, sub);
  const activeItem = props.groups.flatMap((g) => g.items).find((i) => i.id === active) ?? null;

  const [rail, setRail] = useState(props.rail);
  const [drawer, setDrawer] = useState(false);
  const [closed, setClosed] = useState<Record<string, boolean>>({});
  const [, startTransition] = useTransition();
  const drawerRef = useRef<HTMLElement>(null);
  const menuButtonRef = useRef<HTMLButtonElement>(null);

  const toggleRail = useCallback(() => {
    const next = !rail;
    setRail(next);
    startTransition(() => { void setSidebarAction(next ? 'rail' : 'expanded'); });
  }, [rail]);

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      const target = e.target as HTMLElement | null;
      const typing = target && (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA' || target.tagName === 'SELECT' || target.isContentEditable);
      if (e.key === '[' && !typing && !e.ctrlKey && !e.metaKey && !e.altKey) toggleRail();
      if (e.key === 'Escape' && drawer) {
        setDrawer(false);
        menuButtonRef.current?.focus();
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [drawer, toggleRail]);

  useEffect(() => {
    if (drawer) drawerRef.current?.querySelector<HTMLElement>('a, button')?.focus();
  }, [drawer]);

  useEffect(() => { setDrawer(false); }, [pathname]);

  const navLink = (item: ShellItem) => (
    <Link key={item.id} href={item.fullHref} className="nav-item" aria-current={item.id === active ? 'page' : undefined}
      aria-label={rail ? item.label : undefined}>
      <Icon name={item.icon} />
      <span className="nav-label">{item.label}</span>
      <span className="rail-tip" aria-hidden="true">{item.label}</span>
    </Link>
  );

  return (
    <div className="app" data-rail={rail} data-drawer={drawer}>
      <button type="button" className="scrim" aria-label={labels.closeMenu} tabIndex={-1} onClick={() => setDrawer(false)} />
      <aside className="side" ref={drawerRef} id="portal-drawer">
        <div className="brand">
          <span className="brand-mark" aria-hidden="true">{labels.brandMark}</span>
          <span className="brand-text">
            {labels.brand}
            <small>{labels.brandSub}</small>
          </span>
          <button type="button" className="icon-btn only-mobile ml-auto" aria-label={labels.closeMenu} onClick={() => { setDrawer(false); menuButtonRef.current?.focus(); }}>
            <Icon name="close" />
          </button>
        </div>
        <div className="side-mob" role="group" aria-label={labels.tools}>{props.tools}</div>
        <nav className="side-scroll" aria-label={labels.primary}>
          {props.groups.map((g) => {
            const open = !closed[g.key] || g.items.some((i) => i.id === active);
            return (
              <div key={g.key} className="grp" data-open={open}>
                <button type="button" className="grp-h" aria-expanded={open} aria-controls={`grp-${g.key}`}
                  aria-label={labels.toggleGroup[g.key]} onClick={() => setClosed((c) => ({ ...c, [g.key]: open }))}>
                  <span>{g.label}</span>
                  <Icon name="chevron" className="ic chev" />
                </button>
                <div id={`grp-${g.key}`} className="grp-items" hidden={!open}>
                  {g.items.map(navLink)}
                </div>
              </div>
            );
          })}
        </nav>
        <div className="side-foot">
          <button type="button" className="nav-item only-desktop" onClick={toggleRail} aria-label={rail ? labels.expand : labels.collapse}>
            <Icon name={rail ? 'expand' : 'collapse'} />
            <span className="nav-label">{rail ? labels.expand : labels.collapse}</span>
          </button>
          {props.districts.length > 1 ? (
            <details className="relative">
              <summary className="switcher cursor-pointer list-none">
                <span className="sr-only">{labels.switchDistrict}: </span>
                <span className="emblem" aria-hidden="true">{props.districtInitials}</span>
                <span className="sw-text min-w-0 flex-1">
                  <b className="block truncate" data-testid="current-district">{props.districtName}</b>
                  {props.roles.slice(0, 1).map((r) => <span key={r} className="role-badge">{r}</span>)}
                </span>
                <Icon name="swap" className="ic sw-text" />
              </summary>
              <div className="card absolute bottom-full left-0 z-50 mb-2 max-h-80 w-64 overflow-auto p-2">
                <p className="px-2 py-1 text-[11px] font-bold uppercase tracking-[0.09em] text-muted">{labels.yourDistricts}</p>
                <ul>
                  {props.districts.map((d) => (
                    <li key={d.code}>
                      <Link href={`/d/${d.code}`} className="nav-item" aria-current={d.code === props.districtCode ? 'true' : undefined}>
                        <span className="nav-label">{d.name}</span>
                      </Link>
                    </li>
                  ))}
                </ul>
              </div>
            </details>
          ) : (
            <div className="switcher" aria-label={labels.switcher}>
              <span className="emblem" aria-hidden="true">{props.districtInitials}</span>
              <span className="sw-text min-w-0 flex-1">
                <b className="block truncate" data-testid="current-district">{props.districtName}</b>
                {props.roles.slice(0, 1).map((r) => <span key={r} className="role-badge">{r}</span>)}
              </span>
            </div>
          )}
          <div className="me flex items-center gap-2.5 px-1.5">
            <Link href="/me" className="flex min-w-0 flex-1 items-center gap-2.5">
              <span className="avatar" aria-hidden="true">{props.user.initials}</span>
              <span className="me-text min-w-0">
                <b className="block truncate text-sm">{props.user.name}</b>
                <span className="block truncate text-xs text-muted">{props.user.email}</span>
              </span>
            </Link>
            <form action={signOutAction} className="me-text">
              <button type="submit" className="icon-btn" aria-label={labels.signOut} title={labels.signOut}>
                <Icon name="logout" />
              </button>
            </form>
          </div>
        </div>
      </aside>

      <div className="main">
        <header className="topbar">
          <button ref={menuButtonRef} type="button" className="icon-btn only-mobile" aria-label={labels.openMenu}
            aria-expanded={drawer} aria-controls="portal-drawer" onClick={() => setDrawer(true)}>
            <Icon name="menu" />
          </button>
          <p className="truncate text-[17px] font-semibold" aria-live="polite">{activeItem?.label ?? props.districtName}</p>
          <span className="flex-1" />
          <span className="only-desktop text-xs text-muted">{labels.viewing}</span>
          <div className="only-desktop">{props.tools}</div>
        </header>
        <main className="content" id="main" tabIndex={-1}>
          {props.children}
        </main>
      </div>

      <nav className="mtabs" aria-label={labels.tabs} style={{ ['--tabs' as string]: String((props.home ? 1 : 0) + props.tabs.length + 1) }}>
        {props.home ? (
          <Link href={props.home.fullHref} aria-current={props.home.id === active ? 'page' : undefined}>
            <Icon name="home" />
            <span>{labels.home}</span>
          </Link>
        ) : null}
        {props.tabs.map((t) => (
          <Link key={t.id} href={t.fullHref} aria-current={t.id === active ? 'page' : undefined}>
            <Icon name={t.icon} />
            <span className="max-w-full truncate">{t.label}</span>
          </Link>
        ))}
        <button type="button" onClick={() => setDrawer(true)} aria-controls="portal-drawer" aria-expanded={drawer}>
          <Icon name="menu" />
          <span>{labels.menu}</span>
        </button>
      </nav>
    </div>
  );
}
