import type { ReactNode } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { assignmentsIn } from '@serp/auth';
import { buildNav, buildTabBar, type NavItem } from '@serp/module-sdk';
import { LanguageSwitch } from '@/components/language-switch';
import { initials, localName } from '@/lib/names';
import { disabledModules } from '@serp/db';
import { districtHref, enabledManifests } from '@/lib/nav';
import { moduleStates } from '@/server/platform';
import type { DistrictSession } from '@/server/session';
import { ShellClient, type ShellItem } from './shell-client';

/**
 * Server half of the shell: builds the navigation from the module manifests filtered by the user's effective
 * permissions for THIS district (from portal.my_context, already reflecting the aal2 rule) and resolves every
 * label through next-intl. Modules disabled in the district (portal.module_states) are left out. Hiding is not security: each page checks again and RLS decides the rows.
 */
export async function AppShell({ s, children }: { s: DistrictSession; children: ReactNode }) {
  const t = await getTranslations();
  const locale = await getLocale();
  const code = s.district.code;
  // Modules the district has disabled leave the navigation (ADR-26); their routes are refused by requireDistrict.
  const groups = buildNav(enabledManifests(disabledModules(await moduleStates(s.be, code))), s.permissions);
  const bar = buildTabBar(groups);
  const item = (i: NavItem): ShellItem => ({ id: i.id, label: t(i.labelKey), icon: i.icon, href: i.href, fullHref: districtHref(code, i) });
  const districtName = localName(locale, s.district.name_en, s.district.name_te);
  const roles = assignmentsIn(s.ctx, s.district.id).map((a) => localName(locale, a.role_name_en, a.role_name_te));
  const userName = s.ctx.user?.full_name ?? s.session.email ?? '';

  return (
    <ShellClient
      districtCode={code}
      districtName={districtName}
      districtInitials={initials(s.district.name_en)}
      roles={[...new Set(roles)]}
      districts={s.ctx.districts.map((d) => ({ code: d.code, name: localName(locale, d.name_en, d.name_te) }))}
      groups={groups.map((g) => ({ key: g.key, label: t(g.labelKey), items: g.items.map(item) }))}
      home={bar.home ? item(bar.home) : null}
      tabs={bar.tabs.map(item)}
      user={{ name: userName, email: s.session.email ?? '', initials: initials(userName) }}
      rail={s.ctx.preferences.sidebar_state === 'rail'}
      labels={{
        primary: t('nav.primary'), collapse: t('nav.collapse'), expand: t('nav.expand'), openMenu: t('nav.openMenu'),
        closeMenu: t('nav.closeMenu'), menu: t('nav.menu'), home: t('nav.home'), tabs: t('nav.tabs'),
        switcher: t('shell.switcher'), switchDistrict: t('shell.switchDistrict'), yourDistricts: t('shell.yourDistricts'),
        account: t('shell.account'), signOut: t('common.signOut'), viewing: t('shell.viewing', { district: districtName }),
        tools: t('shell.tools'), brand: t('portal.brand'), brandSub: t('portal.brandSub'), brandMark: t('portal.brandMark'),
        toggleGroup: Object.fromEntries(groups.map((g) => [g.key, t('nav.toggleGroup', { group: t(g.labelKey) })])),
      }}
      tools={<LanguageSwitch back={`/d/${code}`} />}
    >
      {children}
    </ShellClient>
  );
}
