import type { Metadata } from 'next';
import Link from 'next/link';
import { forbidden } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { localName } from '@/lib/names';
import { permissionOf } from '@/lib/nav';
import type { Backend } from '@/server/backend';
import { districtGeo, geoUnit } from '@/server/data';
import { requireDistrict } from '@/server/session';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('geography'))('villages') };
}

async function VillageTable({ be, district, mandalId }: { be: Backend; district: string; mandalId: string }) {
  const [t, locale, villages] = await Promise.all([getTranslations('geography'), getLocale(), districtGeo(be, district, mandalId)]);
  return (
    <section className="card" aria-labelledby="villages-title">
      <div className="flex items-center justify-between gap-3 border-b border-border-subtle px-4 py-3">
        <h2 id="villages-title" className="font-semibold">{t('villages')}</h2>
        <span className="text-xs text-muted">{t('shown', { count: villages.length })}</span>
      </div>
      {villages.length === 0 ? <div className="p-4"><EmptyState title={t('emptyVillages')} /></div> : (
        <div className="table-wrap">
          <table className="data-table" data-testid="village-table">
            <thead><tr><th scope="col">{t('name')}</th><th scope="col">{t('nameTe')}</th><th scope="col">{t('lgd')}</th></tr></thead>
            <tbody>
              {villages.map((v) => (
                <tr key={v.id}>
                  <td>{localName(locale, v.name_en, v.name_te)}</td>
                  <td lang="te">{v.name_te ?? '—'}</td>
                  <td className="tabular text-muted">{v.lgd_code ?? '—'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}

/**
 * Villages of one mandal. The mandal must be reachable by the user (portal.geo_unit under RLS); a mandal outside
 * an APM's scope, or of another district, is "access denied" (403) even when the URL is typed by hand.
 */
export default async function MandalPage({ params }: { params: Promise<{ district: string; mandal: string }> }) {
  const { district, mandal } = await params;
  const s = await requireDistrict(district);
  if (!s.permissions.has(permissionOf('geography.units'))) forbidden();
  if (!uuidSchema.safeParse(mandal).success) forbidden();
  const unit = await geoUnit(s.be, district, mandal);
  if (!unit || unit.level !== 'mandal') forbidden();
  const [t, locale] = await Promise.all([getTranslations('geography'), getLocale()]);
  return (
    <div className="grid gap-5" data-help-key="portal.geography">
      <nav aria-label="breadcrumb" className="text-sm">
        <Link href={`/d/${district}/geography`} className="link">{t('back')}</Link>
      </nav>
      <h1 className="text-2xl font-semibold">{t('villagesOf', { mandal: localName(locale, unit.name_en, unit.name_te) })}</h1>
      <Suspense fallback={<LoadingBlock />}>
        <VillageTable be={s.be} district={district} mandalId={unit.id} />
      </Suspense>
      <p className="text-xs text-muted">{t('source')}</p>
    </div>
  );
}
