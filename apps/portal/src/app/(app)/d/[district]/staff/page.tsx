import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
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
          <div className="table-wrap">
            <table className="data-table" data-testid="staff-table">
              <thead>
                <tr><th scope="col">{t('name')}</th><th scope="col">{t('role')}</th><th scope="col">{t('scope')}</th><th scope="col">{t('validity')}</th><th scope="col">{t('status')}</th></tr>
              </thead>
              <tbody>
                {staff.map((a) => (
                  <tr key={a.assignment_id}>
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
                    <td>{a.role_name_en ? localName(locale, a.role_name_en, a.role_name_te) : '—'}</td>
                    <td>{a.scope_name_en ? localName(locale, a.scope_name_en, a.scope_name_te) : t('wholeDistrict')}</td>
                    <td className="tabular whitespace-nowrap text-muted">
                      {a.valid_to ? t('fromTo', { from: formatDay(locale, a.valid_from), to: formatDay(locale, a.valid_to) }) : t('from', { from: formatDay(locale, a.valid_from) })}
                    </td>
                    <td><span className="pill" data-tone={tone(a.state)}>{t(`state.${a.state}`)}</span></td>
                  </tr>
                ))}
              </tbody>
            </table>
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
