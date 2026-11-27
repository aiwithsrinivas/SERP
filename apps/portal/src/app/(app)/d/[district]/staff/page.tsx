import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColCard } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { formatDay, localName } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import { districtInvitations, districtStaff } from '@/server/data';
import { requireDistrict, type DistrictSession } from '@/server/session';
import { districtUserControls } from '@/server/users';
import { revokeInviteAction } from './actions';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('staff'))('title') };
}

/** Staff & users: assignments and invitations the user may see (RLS); "Add user" (primary) and "Invite by email" when permitted. */
// helpKey: portal.staff
export default async function StaffPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireDistrict(district);
  if (!s.permissions.has(permissionOf('identity.staff'))) forbidden();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <StaffContent s={s} district={district} />
    </Suspense>
  );
}

async function StaffContent({ s, district }: { s: DistrictSession; district: string }) {
  const canInvite = s.permissions.has(permissionOf('identity.add_user'));
  const [t, tc, tu, locale, staff, invitations, controls] = await Promise.all([
    getTranslations('staff'), getTranslations('common'), getTranslations('users'), getLocale(), districtStaff(s.be, district),
    districtInvitations(s.be, district), districtUserControls(s.be, district),
  ]);
  const tone = (state: string) => (state === 'active' || state === 'accepted' ? 'ok' : state === 'pending' || state === 'future' ? 'warn' : 'bad');
  const tcol = await getTranslations('collection');
  const roleOf = (a: (typeof staff)[number]) => (a.role_name_en ? localName(locale, a.role_name_en, a.role_name_te) : '—');
  // Grouped by role (from the assignments themselves, never a role-name literal), as compact cards.
  const roleGroups = [...new Set(staff.map(roleOf))].map((r) => ({ id: r, title: r }));
  const items: CollectionItem[] = staff.map((a) => {
    const scope = a.scope_name_en ? localName(locale, a.scope_name_en, a.scope_name_te) : t('wholeDistrict');
    const validity = a.valid_to ? t('fromTo', { from: formatDay(locale, a.valid_from), to: formatDay(locale, a.valid_to) }) : t('from', { from: formatDay(locale, a.valid_from) });
    const name = a.full_name ?? tc('notVisible');
    return {
      id: a.assignment_id,
      group: roleOf(a),
      search: [name, a.email ?? '', roleOf(a), scope].join(' '),
      facets: { state: a.state, scope },
      sort: { name, from: a.valid_from },
      card: (
        <ColCard testId="staff-card" title={name} titleNote={a.email ?? null} tone={tone(a.state)}
          href={a.full_name && controls.get(a.user_id)?.can_manage ? `/d/${district}/staff/users/${a.user_id}` : null}
          chips={<>
            <span className="pill" data-tone={tone(a.state)}>{t(`state.${a.state}`)}</span>
            {a.profile_status === 'suspended' ? <span className="pill" data-tone="bad">{tu('list.deactivated')}</span> : null}
            {controls.get(a.user_id)?.must_change_password ? <span className="pill" data-tone="warn">{tu('list.tempPassword')}</span> : null}
          </>}
          meta={<><span>{scope}</span><span className="tabular">{validity}</span></>} />
      ),
      row: (
        <tr>
          <td>
            <span className="block font-medium">
              {a.full_name && controls.get(a.user_id)?.can_manage ? (
                <Link href={`/d/${district}/staff/users/${a.user_id}`} className="link" title={tu('list.manage', { name: a.full_name })}>{a.full_name}</Link>
              ) : (a.full_name ?? <span className="text-muted">{tc('notVisible')}</span>)}
            </span>
            {a.email ? <span className="block break-all text-xs text-muted">{a.email}</span> : null}
            {a.profile_status === 'suspended' ? <span className="pill mt-1" data-tone="bad">{tu('list.deactivated')}</span> : null}
            {controls.get(a.user_id)?.must_change_password ? <span className="pill mt-1" data-tone="warn">{tu('list.tempPassword')}</span> : null}
          </td>
          <td>{roleOf(a)}</td>
          <td>{scope}</td>
          <td className="tabular whitespace-nowrap text-muted">{validity}</td>
          <td><span className="pill" data-tone={tone(a.state)}>{t(`state.${a.state}`)}</span></td>
        </tr>
      ),
    };
  });

  return (
    <div className="grid gap-5" data-help-key="portal.staff">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h1 className="text-2xl font-semibold">{t('title')}</h1>
        {canInvite ? (
          <div className="flex flex-wrap gap-2">
            <Link href={`/d/${district}/staff/invite`} className="btn btn-ghost">{tu('inviteInstead')}</Link>
            <Link href={`/d/${district}/staff/new`} className="btn btn-primary"><Icon name="userPlus" />{tu('addUser')}</Link>
          </div>
        ) : null}
      </div>

      <section className="card" aria-labelledby="assignments-title">
        <h2 id="assignments-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('assignments')}</h2>
        {staff.length === 0 ? <div className="p-4"><EmptyState title={t('emptyAssignments')} /></div> : (
          <div className="p-3 sm:p-4" data-testid="staff-table">
            <Collection id="staff" testId="staff-items" label={t('assignments')} groups={roleGroups} items={items} pageSize={12}
              open="all"
              columns={[{ label: t('name') }, { label: t('role') }, { label: t('scope') }, { label: t('validity') }, { label: t('status') }]}
              sorts={[{ id: 'name', label: tcol('sortName'), key: 'name', dir: 'asc' }, { id: 'from', label: tcol('sortNewest'), key: 'from', dir: 'desc' }]}
              facets={[
                { id: 'state', label: t('status'), options: [...new Set(staff.map((a) => a.state))].map((x) => ({ value: x, label: t(`state.${x}`) })) },
                { id: 'scope', label: t('scope'), options: [...new Set(items.map((i) => String(i.facets?.scope)))].map((x) => ({ value: x, label: x })) },
              ]} />
          </div>
        )}
      </section>

      <section className="card" aria-labelledby="invitations-title">
        <h2 id="invitations-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('invitations')}</h2>
        {invitations.length === 0 ? <div className="p-4"><EmptyState title={t('emptyInvitations')} /></div> : (
          <div className="table-wrap">
            <table className="data-table" data-testid="invitation-table">
              <thead>
                <tr><th scope="col">{t('email')}</th><th scope="col">{t('role')}</th><th scope="col">{t('scope')}</th><th scope="col">{t('expires')}</th><th scope="col">{t('status')}</th>{canInvite ? <th scope="col"><span className="sr-only">{t('revoke')}</span></th> : null}</tr>
              </thead>
              <tbody>
                {invitations.map((i) => (
                  <tr key={i.id}>
                    <td className="break-all">{i.email}</td>
                    <td>{i.role_name_en ? localName(locale, i.role_name_en, i.role_name_te) : '—'}</td>
                    <td>{i.scope_name_en ? localName(locale, i.scope_name_en, i.scope_name_te) : t('wholeDistrict')}</td>
                    <td className="tabular whitespace-nowrap text-muted">{formatDay(locale, i.expires_at)}</td>
                    <td><span className="pill" data-tone={tone(i.status)}>{t(`invitationStatus.${i.status}`)}</span></td>
                    {canInvite ? (
                      <td>
                        {i.status === 'pending' ? (
                          <form action={revokeInviteAction}>
                            <input type="hidden" name="district" value={district} />
                            <input type="hidden" name="id" value={i.id} />
                            <button type="submit" className="btn btn-ghost min-h-[34px] px-3 py-1 text-xs" aria-label={t('revokeLabel', { email: i.email })}>{t('revoke')}</button>
                          </form>
                        ) : null}
                      </td>
                    ) : null}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </div>
  );
}
