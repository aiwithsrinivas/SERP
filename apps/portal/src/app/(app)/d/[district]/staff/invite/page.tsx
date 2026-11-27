import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { localName } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import { authMode } from '@/server/config';
import { districtGeo, inviteRoles } from '@/server/data';
import { requireDistrict, type DistrictSession } from '@/server/session';
import { InviteForm } from './invite-form';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('invite'))('title') };
}

/**
 * Invite user. The role list is what the database says the user may grant here (portal.invite_roles); the area
 * list is the mandals the user can reach. The database re-checks everything on insert (RLS).
 */
// helpKey: portal.invite
export default async function InvitePage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireDistrict(district);
  if (!s.permissions.has(permissionOf('identity.add_user'))) forbidden();
  return (
    <Suspense fallback={<LoadingBlock />}>
      <InviteContent s={s} district={district} />
    </Suspense>
  );
}

async function InviteContent({ s, district }: { s: DistrictSession; district: string }) {
  const [t, locale, roles, mandals] = await Promise.all([
    getTranslations('invite'), getLocale(), inviteRoles(s.be, district), districtGeo(s.be, district, null),
  ]);
  return (
    <div className="grid max-w-2xl gap-5" data-help-key="portal.invite">
      <nav aria-label="breadcrumb" className="text-sm">
        <Link href={`/d/${district}/staff`} className="link">{(await getTranslations('staff'))('title')}</Link>
      </nav>
      <div>
        <h1 className="text-2xl font-semibold">{t('title')}</h1>
        <p className="mt-1 text-sm text-muted">{t('intro')}</p>
      </div>
      {roles.length === 0 ? <EmptyState title={t('noRoles')} /> : (
        <div className="card p-5">
          <InviteForm
            district={district}
            local={authMode() === 'local'}
            roles={roles.map((r) => ({ id: r.id, name: localName(locale, r.name_en, r.name_te), mfa: r.mfa_required }))}
            mandals={mandals.map((m) => ({ id: m.id, name: localName(locale, m.name_en, m.name_te) }))}
          />
        </div>
      )}
    </div>
  );
}
