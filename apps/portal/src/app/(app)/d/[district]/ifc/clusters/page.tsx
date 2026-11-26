import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { IFC_PHASES, LSC_STATUSES } from '@serp/db/ifc';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { TrustChip } from '@/components/agri/trust-chip';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { IFC_PERMISSIONS, matches, num, percent, placeName } from '@/lib/agri-view';
import { listClusters, requireIfc, type IfcSession } from '@/server/ifc';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('ifc'))('clusters.title') };
}

type Filters = { q?: string; mandal?: string; phase?: string; lsc?: string };

/** Cluster list with filters (code / name, phase, mandal, LSC status). RLS: an APM sees the clusters of their mandal only. */
// helpKey: ifc.clusters
export default async function ClustersPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<Filters> }) {
  const { district } = await params;
  const s = await requireIfc(district);
  return <Suspense fallback={<LoadingBlock />}><Clusters s={s} district={district} f={await searchParams} /></Suspense>;
}

async function Clusters({ s, district, f }: { s: IfcSession; district: string; f: Filters }) {
  const [t, tc, locale, rows] = await Promise.all([getTranslations('ifc'), getTranslations('chc'), getLocale(), listClusters(s.be, district)]);
  const root = `/d/${district}/ifc`;
  const mandals = [...new Map(rows.map((r) => [r.geo_unit_id, placeName(locale, r.mandal_name_en, r.mandal_name_te)])).entries()]
    .sort((a, b) => a[1].localeCompare(b[1]));
  const shown = rows.filter((r) => matches(f.q ?? '', r.cluster_code, r.name_en, r.name_te)
    && (!f.mandal || r.geo_unit_id === f.mandal)
    && (!f.phase || r.phase === f.phase)
    && (!f.lsc || (r.lsc_status ?? 'not_started') === f.lsc));
  const filtered = Boolean(f.q || f.mandal || f.phase || f.lsc);
  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('clusters.title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('clusters.intro')}</p>
        </div>
        {s.permissions.has(IFC_PERMISSIONS.create)
          ? <Link href={`${root}/clusters/new`} className="btn btn-primary"><Icon name="plus" />{t('clusters.new')}</Link> : null}
      </div>
      {rows.length > 0 ? (
        <form method="get" className="card filters p-4" role="search" aria-label={tc('filters.label')}>
          <div className="grid gap-1.5">
            <label htmlFor="flt-q" className="text-sm font-medium">{tc('filters.search')}</label>
            <input id="flt-q" name="q" className="input" defaultValue={f.q ?? ''} />
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="flt-mandal" className="text-sm font-medium">{t('cluster.fields.mandal')}</label>
            <select id="flt-mandal" name="mandal" className="input" defaultValue={f.mandal ?? ''}>
              <option value="">{tc('filters.all')}</option>
              {mandals.map(([id, name]) => <option key={id} value={id}>{name}</option>)}
            </select>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="flt-phase" className="text-sm font-medium">{t('cluster.fields.phase')}</label>
            <select id="flt-phase" name="phase" className="input" defaultValue={f.phase ?? ''}>
              <option value="">{tc('filters.all')}</option>
              {IFC_PHASES.map((v) => <option key={v} value={v}>{t(`vocab.phase.${v}`)}</option>)}
            </select>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="flt-lsc" className="text-sm font-medium">{t('lsc.fields.status')}</label>
            <select id="flt-lsc" name="lsc" className="input" defaultValue={f.lsc ?? ''}>
              <option value="">{tc('filters.all')}</option>
              {LSC_STATUSES.map((v) => <option key={v} value={v}>{t(`vocab.lscStatus.${v}`)}</option>)}
            </select>
          </div>
          <div className="flex flex-wrap gap-2">
            <button type="submit" className="btn btn-primary">{tc('filters.apply')}</button>
            {filtered ? <Link href={`${root}/clusters`} className="btn btn-ghost">{tc('filters.clear')}</Link> : null}
          </div>
        </form>
      ) : null}
      {rows.length === 0 ? (
        <EmptyState title={t('clusters.empty')}><p>{t('clusters.emptyHint')}</p></EmptyState>
      ) : shown.length === 0 ? (
        <EmptyState title={tc('filters.none')}><p>{tc('filters.noneHint')}</p></EmptyState>
      ) : (
        <ScrollRegion label={t('clusters.title')}>
          <table className="data-table" data-testid="cluster-table">
            <caption className="sr-only">{t('clusters.caption', { n: shown.length })}</caption>
            <thead>
              <tr>
                <th scope="col">{t('cluster.fields.name')}</th>
                <th scope="col">{t('cluster.fields.phase')}</th>
                <th scope="col">{t('cluster.fields.mandal')}</th>
                <th scope="col">{t('clusters.householdsCol')}</th>
                <th scope="col">{t('lsc.fields.status')}</th>
                <th scope="col">{t('clusters.quarterCol')}</th>
                <th scope="col">{t('cluster.fields.fpo')}</th>
                <th scope="col">{tc('shared.trustLabel')}</th>
              </tr>
            </thead>
            <tbody>
              {shown.map((r) => (
                <tr key={r.id}>
                  <td>
                    <Link href={`${root}/clusters/${r.id}`} className="link font-medium">{placeName(locale, r.name_en, r.name_te)}</Link>
                    <span className="block text-xs text-muted">{r.cluster_code}</span>
                  </td>
                  <td>{t(`vocab.phase.${r.phase}`)}</td>
                  <td>{placeName(locale, r.mandal_name_en, r.mandal_name_te)}</td>
                  <td className="tabular">{num(locale, r.covered_households)} / {num(locale, r.target_households)}</td>
                  <td><span className="pill" data-tone={r.lsc_status === 'operational' ? 'ok' : r.lsc_status === 'premises_identified' ? 'warn' : 'bad'}>{t(`vocab.lscStatus.${r.lsc_status ?? 'not_started'}`)}</span></td>
                  <td className="tabular">{r.quarter_lines === 0 ? '—' : percent(locale, r.quarter_progress)}</td>
                  <td className="text-sm text-muted">
                    {!r.linked_fpo_institution_id ? tc('shared.notLinked')
                      : r.linked_fpo_name_en ? placeName(locale, r.linked_fpo_name_en, r.linked_fpo_name_te) : tc('shared.link.notVisible')}
                  </td>
                  <td><TrustChip level={r.trust_level} label={tc(`shared.trust.${r.trust_level}`)} /></td>
                </tr>
              ))}
            </tbody>
          </table>
        </ScrollRegion>
      )}
    </div>
  );
}
