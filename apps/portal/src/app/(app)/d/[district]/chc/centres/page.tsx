import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { CENTRE_STATUSES } from '@serp/db/chc';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { TrustChip } from '@/components/agri/trust-chip';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { CHC_PERMISSIONS, matches, num, placeName, rupees } from '@/lib/agri-view';
import { listCentres, requireChc, type ChcSession } from '@/server/chc';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('chc'))('centres.title') };
}

type Filters = { q?: string; mandal?: string; status?: string; equipment?: string };

/** Centre list with filters (name, mandal, status, implements not working). RLS: an APM sees the centres of their mandal only. */
// helpKey: chc.centres
export default async function CentresPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<Filters> }) {
  const { district } = await params;
  const s = await requireChc(district);
  return <Suspense fallback={<LoadingBlock />}><Centres s={s} district={district} f={await searchParams} /></Suspense>;
}

async function Centres({ s, district, f }: { s: ChcSession; district: string; f: Filters }) {
  const [t, locale, rows] = await Promise.all([getTranslations('chc'), getLocale(), listCentres(s.be, district)]);
  const root = `/d/${district}/chc`;
  const mandals = [...new Map(rows.filter((r) => r.mandal_id).map((r) => [r.mandal_id!, placeName(locale, r.mandal_name_en, r.mandal_name_te)])).entries()]
    .sort((a, b) => a[1].localeCompare(b[1]));
  const shown = rows.filter((r) => matches(f.q ?? '', r.name_en, r.name_te, r.place_name_en, r.place_name_te)
    && (!f.mandal || r.mandal_id === f.mandal)
    && (!f.status || r.status === f.status)
    && (f.equipment !== 'not_working' || r.equipment_working < r.equipment_total));
  const filtered = Boolean(f.q || f.mandal || f.status || f.equipment);
  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('centres.title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('centres.intro')}</p>
        </div>
        {s.permissions.has(CHC_PERMISSIONS.create)
          ? <Link href={`${root}/centres/new`} className="btn btn-primary"><Icon name="plus" />{t('centres.new')}</Link> : null}
      </div>
      {rows.length > 0 ? (
        <form method="get" className="card filters p-4" role="search" aria-label={t('filters.label')}>
          <div className="grid gap-1.5">
            <label htmlFor="flt-q" className="text-sm font-medium">{t('filters.search')}</label>
            <input id="flt-q" name="q" className="input" defaultValue={f.q ?? ''} />
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="flt-mandal" className="text-sm font-medium">{t('fields.mandal')}</label>
            <select id="flt-mandal" name="mandal" className="input" defaultValue={f.mandal ?? ''}>
              <option value="">{t('filters.all')}</option>
              {mandals.map(([id, name]) => <option key={id} value={id}>{name}</option>)}
            </select>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="flt-status" className="text-sm font-medium">{t('centre.fields.status')}</label>
            <select id="flt-status" name="status" className="input" defaultValue={f.status ?? ''}>
              <option value="">{t('filters.all')}</option>
              {CENTRE_STATUSES.map((v) => <option key={v} value={v}>{t(`vocab.status.${v}`)}</option>)}
            </select>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="flt-eq" className="text-sm font-medium">{t('overview.equipment')}</label>
            <select id="flt-eq" name="equipment" className="input" defaultValue={f.equipment ?? ''}>
              <option value="">{t('filters.all')}</option>
              <option value="not_working">{t('filters.someNotWorking')}</option>
            </select>
          </div>
          <div className="flex flex-wrap gap-2">
            <button type="submit" className="btn btn-primary">{t('filters.apply')}</button>
            {filtered ? <Link href={`${root}/centres`} className="btn btn-ghost">{t('filters.clear')}</Link> : null}
          </div>
        </form>
      ) : null}
      {rows.length === 0 ? (
        <EmptyState title={t('centres.empty')}><p>{t('centres.emptyHint')}</p></EmptyState>
      ) : shown.length === 0 ? (
        <EmptyState title={t('filters.none')}><p>{t('filters.noneHint')}</p></EmptyState>
      ) : (
        <ScrollRegion label={t('centres.title')}>
          <table className="data-table" data-testid="centre-table">
            <caption className="sr-only">{t('centres.caption', { n: shown.length })}</caption>
            <thead>
              <tr>
                <th scope="col">{t('centre.fields.name')}</th>
                <th scope="col">{t('fields.mandal')}</th>
                <th scope="col">{t('centre.fields.status')}</th>
                <th scope="col">{t('centres.equipmentCol')}</th>
                <th scope="col">{t('centres.hiresMonth')}</th>
                <th scope="col">{t('centres.revenueYear')}</th>
                <th scope="col">{t('shared.trustLabel')}</th>
              </tr>
            </thead>
            <tbody>
              {shown.map((r) => (
                <tr key={r.id}>
                  <td>
                    <Link href={`${root}/centres/${r.id}`} className="link font-medium">{placeName(locale, r.name_en, r.name_te)}</Link>
                    {r.place_level === 'village' ? <span className="block text-xs text-muted">{placeName(locale, r.place_name_en, r.place_name_te)}</span> : null}
                  </td>
                  <td>{placeName(locale, r.mandal_name_en, r.mandal_name_te) || '—'}</td>
                  <td>{t(`vocab.status.${r.status}`)}</td>
                  <td className="tabular">
                    {t('centres.workingOf', { working: num(locale, r.equipment_working), total: num(locale, r.equipment_total) })}
                  </td>
                  <td className="tabular">{num(locale, r.hires_month)}</td>
                  <td className="tabular">{rupees(locale, r.revenue_year)}</td>
                  <td><TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></td>
                </tr>
              ))}
            </tbody>
          </table>
        </ScrollRegion>
      )}
    </div>
  );
}
