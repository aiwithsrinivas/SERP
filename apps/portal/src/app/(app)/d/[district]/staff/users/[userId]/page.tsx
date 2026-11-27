import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden, notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { LoadingBlock } from '@/components/loading-block';
import { formatDay, localName } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import { districtStaff } from '@/server/data';
import { requireDistrict, type DistrictSession } from '@/server/session';
import { districtUser } from '@/server/users';
import { UserAccountActions } from './user-account-actions';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('users.user'))('title') };
}

/**
 * One account of the district (ROLE_PERMISSION_MATRIX §1.3): profile, roles here and, when the database says the viewer
 * may manage it (portal.district_user.can_manage = authz.can_update_profile, not oneself), Reset password and
 * Deactivate / Reactivate. No row = not visible in the viewer's scope (404).
 */
// helpKey: portal.add-user
export default async function UserPage({ params }: { params: Promise<{ district: string; userId: string }> }) {
  const { district, userId } = await params;
  const s = await requireDistrict(district);
  if (!s.permissions.has(permissionOf('identity.staff'))) forbidden();
  if (!uuidSchema.safeParse(userId).success) notFound();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <UserContent s={s} district={district} userId={userId} />
    </Suspense>
  );
}

async function UserContent({ s, district, userId }: { s: DistrictSession; district: string; userId: string }) {
  const [t, ts, locale, user, staff] = await Promise.all([
    getTranslations('users'), getTranslations('staff'), getLocale(), districtUser(s.be, district, userId), districtStaff(s.be, district),
  ]);
  if (!user) notFound();
  const roles = staff.filter((a) => a.user_id === userId);
  const tone = user.status === 'active' ? 'ok' : user.status === 'suspended' ? 'bad' : 'warn';
  return (
    <div className="grid max-w-3xl gap-5" data-help-key="portal.add-user">
      <nav aria-label="breadcrumb" className="text-sm">
        <Link href={`/d/${district}/staff`} className="link">{ts('title')}</Link>
      </nav>
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-2xl font-semibold">{user.full_name ?? user.email ?? t('user.title')}</h1>
        <span className="pill" data-tone={tone} data-testid="account-status">{t(`user.statusLabel.${user.status}`)}</span>
      </div>

      <section className="card p-5" aria-labelledby="account-title">
        <h2 id="account-title" className="sr-only">{t('user.title')}</h2>
        <dl className="grid gap-3 sm:grid-cols-[12rem_1fr]">
          <dt className="text-sm text-muted">{t('user.email')}</dt>
          <dd className="break-all">{user.email ?? t('user.none')}</dd>
          <dt className="text-sm text-muted">{t('user.officePhone')}</dt>
          <dd className="tabular">{user.office_phone ?? t('user.none')}</dd>
          <dt className="text-sm text-muted">{t('user.status')}</dt>
          <dd>{t(`user.statusLabel.${user.status}`)}</dd>
        </dl>
        {user.must_change_password && user.temporary_password_at ? (
          <p className="mt-4 text-sm" data-testid="temporary-password-pending">
            {t('user.tempPassword', { date: formatDay(locale, user.temporary_password_at) })}
          </p>
        ) : null}
      </section>

      <section className="card" aria-labelledby="roles-title">
        <h2 id="roles-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('user.roles')}</h2>
        <ul className="grid gap-2 p-4">
          {roles.map((a) => (
            <li key={a.assignment_id} className="flex flex-wrap items-center gap-2 text-sm">
              <span className="font-medium">{a.role_name_en ? localName(locale, a.role_name_en, a.role_name_te) : '—'}</span>
              <span className="text-muted">· {a.scope_name_en ? localName(locale, a.scope_name_en, a.scope_name_te) : ts('wholeDistrict')}</span>
              <span className="pill" data-tone={a.state === 'active' ? 'ok' : a.state === 'future' ? 'warn' : 'bad'}>{ts(`state.${a.state}`)}</span>
            </li>
          ))}
        </ul>
      </section>

      {user.can_manage ? (
        <UserAccountActions district={district} userId={userId} email={user.email ?? ''} status={user.status} />
      ) : (
        <p className="text-sm text-muted" data-testid="account-view-only">{t('user.viewOnly')}</p>
      )}
    </div>
  );
}
