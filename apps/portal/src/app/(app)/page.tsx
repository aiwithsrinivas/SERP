import type { Metadata } from 'next';
import Link from 'next/link';
import { redirect } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { assignmentsIn } from '@serp/auth';
import { AccountFrame } from '@/components/account-frame';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { initials, localName } from '@/lib/names';
import { requirePortalSession } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('chooser'))('title') };
}

const STATUS = ['pilot', 'live', 'planned', 'onboarding', 'suspended'] as const;

/** District chooser (PORTAL_SCREEN_INVENTORY §1). A user with exactly one district goes straight to it. */
export default async function DistrictChooser() {
  const s = await requirePortalSession();
  if (s.ctx.districts.length === 1) redirect(`/d/${s.ctx.districts[0]!.code}`);
  const t = await getTranslations('chooser');
  const locale = await getLocale();
  return (
    <AccountFrame back="/">
      <h1 className="text-2xl font-semibold">{t('title')}</h1>
      <p className="mt-1 text-sm text-muted">{t('intro')}</p>
      <div className="mt-6">
        {s.ctx.districts.length === 0 ? (
          <EmptyState title={t('empty')} />
        ) : (
          <ul className="grid gap-3 sm:grid-cols-2" aria-label={t('title')}>
            {s.ctx.districts.map((d) => {
              const name = localName(locale, d.name_en, d.name_te);
              const roles = [...new Set(assignmentsIn(s.ctx, d.id).map((a) => localName(locale, a.role_name_en, a.role_name_te)))];
              const status = (STATUS as readonly string[]).includes(d.status) ? t(`status.${d.status as (typeof STATUS)[number]}`) : d.status;
              return (
                <li key={d.id}>
                  <Link href={`/d/${d.code}`} className="card flex items-center gap-3 p-4 hover:bg-surface-raised">
                    <span className="emblem" aria-hidden="true">{initials(d.name_en)}</span>
                    <span className="min-w-0 flex-1">
                      <b className="block truncate">{name}</b>
                      <span className="mt-1 flex flex-wrap gap-1.5">
                        <span className="pill" data-tone={d.status === 'pilot' || d.status === 'live' ? 'ok' : undefined}>{status}</span>
                        {roles.slice(0, 2).map((r) => <span key={r} className="role-badge">{r}</span>)}
                      </span>
                    </span>
                    <Icon name="arrow" />
                  </Link>
                </li>
              );
            })}
          </ul>
        )}
      </div>
    </AccountFrame>
  );
}
