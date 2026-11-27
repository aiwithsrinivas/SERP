import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { localName } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import { districtGeo, inviteRoles } from '@/server/data';
import { requireDistrict, type DistrictSession } from '@/server/session';
import { AddUserForm } from './add-user-form';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('users.new'))('title') };
}

/**
 * Add user (ROLE_PERMISSION_MATRIX §1.3). The role list is what the database says the administrator may grant here
 * (portal.invite_roles = authz.can_invite); the area list is the mandals they can reach. The database re-checks
 * everything when the request is recorded (portal.add_user_begin, invitation RLS).
 */
// helpKey: portal.add-user
export default async function AddUserPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireDistrict(district);
  if (!s.permissions.has(permissionOf('identity.add_user'))) forbidden();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <AddUserContent s={s} district={district} />
    </Suspense>
  );
}

async function AddUserContent({ s, district }: { s: DistrictSession; district: string }) {
  const [t, ts, locale, roles, mandals] = await Promise.all([
    getTranslations('users'), getTranslations('staff'), getLocale(), inviteRoles(s.be, district), districtGeo(s.be, district, null),
  ]);
  return (
    <div className="grid max-w-2xl gap-5" data-help-key="portal.add-user">
      <nav aria-label="breadcrumb" className="text-sm">
        <Link href={`/d/${district}/staff`} className="link">{ts('title')}</Link>
      </nav>
      <div>
        <h1 className="text-2xl font-semibold">{t('new.title')}</h1>
        <p className="mt-1 text-sm text-muted">{t('new.intro')}</p>
      </div>
      {roles.length === 0 ? <EmptyState title={t('new.noRoles')} /> : (
        <div className="card p-5">
          <AddUserForm
            district={district}
            roles={roles.map((r) => ({ id: r.id, name: localName(locale, r.name_en, r.name_te), mfa: r.mfa_required }))}
            mandals={mandals.map((m) => ({ id: m.id, name: localName(locale, m.name_en, m.name_te) }))}
          />
        </div>
      )}
      <p className="text-sm text-muted">
        {t('new.inviteNote')}{' '}
        <Link href={`/d/${district}/staff/invite`} className="link">{t('inviteInstead')}</Link>
      </p>
    </div>
  );
}
