import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { localName } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import type { Backend } from '@/server/backend';
import { districtGeo } from '@/server/data';
import { requireDistrict } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('geography'))('title') };
}

async function MandalTable({ be, district }: { be: Backend; district: string }) {
  const [t, locale, mandals] = await Promise.all([getTranslations('geography'), getLocale(), districtGeo(be, district, null)]);
  return (
    <section className="card" aria-labelledby="mandals-title">
      <div className="flex items-center justify-between gap-3 border-b border-border-subtle px-4 py-3">
        <h2 id="mandals-title" className="font-semibold">{t('mandals')}</h2>
        <span className="text-xs text-muted">{t('shown', { count: mandals.length })}</span>
      </div>
      {mandals.length === 0 ? <div className="p-4"><EmptyState title={t('emptyMandals')} /></div> : (
        <div className="table-wrap">
          <table className="data-table" data-testid="mandal-table">
            <thead>
              <tr><th scope="col">{t('name')}</th><th scope="col">{t('nameTe')}</th><th scope="col">{t('lgd')}</th><th scope="col" className="text-right">{t('villageCount')}</th></tr>
            </thead>
            <tbody>
              {mandals.map((m) => (
                <tr key={m.id}>
                  <td><Link className="link" href={`/d/${district}/geography/${m.id}`}>{localName(locale, m.name_en, m.name_te)}</Link></td>
                  <td lang="te">{m.name_te ?? '—'}</td>
                  <td className="tabular text-muted">{m.lgd_code ?? '—'}</td>
                  <td className="tabular text-right">{m.child_count}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}

/** Mandals of the district from geo.geo_units; RLS (authz.can_reach) limits them to the user's scope. */
// helpKey: portal.geography
export default async function GeographyPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireDistrict(district);
  if (!s.permissions.has(permissionOf('geography.units'))) forbidden();
  const t = await getTranslations('geography');
  return (
    <div className="grid gap-5" data-help-key="portal.geography">
      <div>
        <h1 className="text-2xl font-semibold">{t('title')}</h1>
        <p className="mt-1 text-sm text-muted">{t('scopeNote')}</p>
      </div>
      <Suspense fallback={<LoadingBlock />}>
        <MandalTable be={s.be} district={district} />
      </Suspense>
      <p className="text-xs text-muted">{t('source')}</p>
    </div>
  );
}
