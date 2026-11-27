import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { IFC_PHASES, shiftQuarter } from '@serp/db/ifc';
import { Collection } from '@/components/collection/collection';
import { ColCard, ColChip } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { Kpi } from '@/components/agri/kpi';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { IFC_PERMISSIONS, monthLabel, num, percent, placeName, quarterParam } from '@/lib/agri-view';
import { requireIfc, type IfcSession } from '@/server/ifc';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('ifc'))('title') };
}

/** IFC overview: clusters by phase and mandal, households (counts), LSC status and plan vs achievement of a quarter. */
// helpKey: ifc.clusters
export default async function IfcOverviewPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<{ q?: string }> }) {
  const { district } = await params;
  const quarter = quarterParam((await searchParams).q);
  const s = await requireIfc(district, undefined, quarter);
  return <Suspense fallback={<LoadingBlock />}><Overview s={s} district={district} /></Suspense>;
}

function Meter({ share, label }: { share: number | null; label: string }) {
  return (
    <span className="grid gap-1">
      <span className="agri-meter" role="img" aria-label={label}><span style={{ width: `${Math.round((share ?? 0) * 100)}%` }} /></span>
    </span>
  );
}

async function Overview({ s, district }: { s: IfcSession; district: string }) {
  const [t, locale] = await Promise.all([getTranslations('ifc'), getLocale()]);
  const o = s.overview;
  const root = `/d/${district}/ifc`;
  const withLines = o.progress.filter((p) => p.lines > 0 && p.progress !== null);
  const avg = (k: 'progress' | 'progress_verified') => (withLines.length ? withLines.reduce((n, p) => n + (p[k] ?? 0), 0) / withLines.length : null);
  const quarterName = `${monthLabel(locale, o.quarter.start)} – ${monthLabel(locale, o.quarter.end)}`;
  const add = s.permissions.has(IFC_PERMISSIONS.create)
    ? <Link href={`${root}/clusters/new`} className="btn btn-primary"><Icon name="plus" />{t('clusters.new')}</Link> : null;
  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('intro')}</p>
        </div>
        {add}
      </div>
      {o.clusters.total === 0 ? (
        <EmptyState title={t('overview.emptyTitle')}><p>{t('overview.emptyBody')}</p></EmptyState>
      ) : (
        <>
          <div className="agri-kpi-grid" data-testid="ifc-kpis">
            <Kpi testId="kpi-clusters" label={t('overview.clusters')} value={num(locale, o.clusters.total)}
              sub={t('overview.byPhases', { one: num(locale, o.clusters.phase_i), two: num(locale, o.clusters.phase_ii), three: num(locale, o.clusters.phase_iii) })} />
            <Kpi testId="kpi-households" label={t('overview.households')}
              value={`${num(locale, o.clusters.covered_households)} / ${num(locale, o.clusters.target_households)}`}
              sub={t('overview.householdsSub', { n: num(locale, o.clusters.with_covered_count), total: num(locale, o.clusters.total) })} />
            <Kpi testId="kpi-lsc" label={t('overview.lscOperational')} value={`${num(locale, o.lsc.operational)} / ${num(locale, o.clusters.total)}`}
              sub={t('overview.lscSub', { premises: num(locale, o.lsc.premises_identified), notStarted: num(locale, o.lsc.not_started) })} />
            <Kpi testId="kpi-progress" label={t('overview.quarterProgress')} value={percent(locale, avg('progress'))}
              sub={t('overview.verifiedProgress', { pct: percent(locale, avg('progress_verified')) })} />
          </div>
          <Notice tone="info">{t('overview.countsNote')}</Notice>
          <section className="card" aria-labelledby="progress-title">
            <div className="flex flex-wrap items-center justify-between gap-3 border-b border-border-subtle px-4 py-3">
              <h2 id="progress-title" className="font-semibold">{t('overview.planVsAchievement', { quarter: quarterName })}</h2>
              <nav aria-label={t('plan.quarterNav')} className="flex gap-2 text-sm">
                <Link className="btn btn-ghost btn-sm" href={`${root}?q=${shiftQuarter(o.quarter.start, -1)}`}>{t('plan.previous')}</Link>
                <Link className="btn btn-ghost btn-sm" href={`${root}?q=${shiftQuarter(o.quarter.start, 1)}`}>{t('plan.next')}</Link>
              </nav>
            </div>
            <div className="p-3 sm:p-4">
              {/* One card per cluster (collection pattern): search, phase chips, lowest progress first, cards / table. */}
              <Collection id="ifc-progress" testId="ifc-progress" label={t('overview.planVsAchievement', { quarter: quarterName })} flat
                groups={[{ id: 'all', title: t('overview.planVsAchievement', { quarter: quarterName }) }]} pageSize={12}
                items={o.progress.map((p) => {
                  const name = placeName(locale, p.name_en, p.name_te);
                  const href = `${root}/clusters/${p.cluster_id}/plan?q=${o.quarter.start}`;
                  return {
                    id: p.cluster_id,
                    group: 'all',
                    search: [p.cluster_code, p.name_en, p.name_te ?? ''].join(' '),
                    facets: { phase: p.phase, plan: p.lines === 0 ? 'none' : 'planned' },
                    sort: { name, progress: p.lines === 0 ? null : p.progress },
                    card: (
                      <ColCard testId="progress-card" title={name} titleNote={p.cluster_code} href={href}
                        chips={<ColChip tone="info">{t(`vocab.phase.${p.phase}`)}</ColChip>}
                        meta={<span>{t('overview.lines')}: <b className="tabular">{num(locale, p.lines)}</b></span>}
                        progress={p.lines === 0 ? null : { pct: (p.progress ?? 0) * 100, label: percent(locale, p.progress) }}
                        value={p.lines === 0 ? t('overview.noPlan') : null}
                        footer={p.lines === 0 ? null : <span>{t('overview.progressVerified')}: <b className="tabular">{percent(locale, p.progress_verified)}</b></span>} />
                    ),
                    row: (
                      <tr>
                        <th scope="row" className="text-left font-medium normal-case tracking-normal text-fg">
                          <Link className="link" href={href}>{name}</Link>
                          <span className="block text-xs text-muted">{p.cluster_code}</span>
                        </th>
                        <td>{t(`vocab.phase.${p.phase}`)}</td>
                        <td className="tabular">{num(locale, p.lines)}</td>
                        <td className="min-w-32">
                          {p.lines === 0 ? <span className="text-muted">{t('overview.noPlan')}</span> : (
                            <span className="grid gap-1"><Meter share={p.progress} label={percent(locale, p.progress)} /><span className="tabular text-sm">{percent(locale, p.progress)}</span></span>
                          )}
                        </td>
                        <td className="tabular">{p.lines === 0 ? '—' : percent(locale, p.progress_verified)}</td>
                      </tr>
                    ),
                  };
                })}
                columns={[
                  { label: t('cluster.fields.name') }, { label: t('cluster.fields.phase') }, { label: t('overview.lines') },
                  { label: t('overview.progress') }, { label: t('overview.progressVerified') },
                ]}
                sorts={[
                  { id: 'progress', label: t('overview.sort.progress'), key: 'progress', dir: 'asc' },
                  { id: 'name', label: t('clusters.sort.name'), key: 'name', dir: 'asc' },
                ]}
                facets={[
                  { id: 'phase', label: t('cluster.fields.phase'), options: IFC_PHASES.map((v) => ({ value: v, label: t(`vocab.phase.${v}`) })) },
                  { id: 'plan', label: t('overview.lines'), options: [{ value: 'none', label: t('overview.noPlan') }] },
                ]} />
            </div>
            <p className="px-4 py-3 text-xs text-muted">{t('overview.progressNote')}</p>
          </section>
          <section className="card" aria-labelledby="mandal-title">
            <h2 id="mandal-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('overview.byMandal')}</h2>
            <ScrollRegion label={t('overview.byMandal')} card={false}>
              <table className="data-table" data-testid="ifc-by-mandal">
                <thead>
                  <tr>
                    <th scope="col">{t('cluster.fields.mandal')}</th>
                    <th scope="col">{t('overview.clusters')}</th>
                    <th scope="col">{t('vocab.phase.I')}</th>
                    <th scope="col">{t('vocab.phase.II')}</th>
                    <th scope="col">{t('vocab.phase.III')}</th>
                    <th scope="col">{t('cluster.fields.target')}</th>
                    <th scope="col">{t('cluster.fields.covered')}</th>
                  </tr>
                </thead>
                <tbody>
                  {o.by_mandal.map((m) => (
                    <tr key={m.mandal_id}>
                      <th scope="row" className="text-left font-medium normal-case tracking-normal text-fg">
                        <Link className="link" href={`${root}/clusters?mandal=${m.mandal_id}`}>{placeName(locale, m.name_en, m.name_te)}</Link>
                      </th>
                      <td className="tabular">{num(locale, m.clusters)}</td>
                      <td className="tabular">{num(locale, m.phase_i)}</td>
                      <td className="tabular">{num(locale, m.phase_ii)}</td>
                      <td className="tabular">{num(locale, m.phase_iii)}</td>
                      <td className="tabular">{num(locale, m.target_households)}</td>
                      <td className="tabular">{num(locale, m.covered_households)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </ScrollRegion>
          </section>
        </>
      )}
    </div>
  );
}
