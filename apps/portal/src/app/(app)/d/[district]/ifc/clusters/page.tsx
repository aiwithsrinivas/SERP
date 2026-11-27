import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { IFC_PHASES, LSC_STATUSES } from '@serp/db/ifc';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColChip, ColDistribution, ColStats, type Tone } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { TrustChip } from '@/components/agri/trust-chip';
import { IFC_PERMISSIONS, num, percent, placeName } from '@/lib/agri-view';
import { listClusters, requireIfc, type IfcSession } from '@/server/ifc';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('ifc'))('clusters.title') };
}

type Filters = { q?: string; mandal?: string; phase?: string; lsc?: string };

const LSC_TONE: Record<string, Tone> = { operational: 'ok', premises_identified: 'warn', not_started: 'bad' };

/**
 * Cluster list as cards grouped by mandal (collection pattern): search by code or name, chips for phase, LSC status,
 * linked FPO and trust level, sort, cards / table. RLS: an APM sees the clusters of their mandal only, so all visible
 * clusters are loaded and filtered in the browser; `?mandal=`, `?phase=`, `?lsc=` preselect a chip. *Edit* for holders
 * of ifc.cluster.update (the database decides again).
 */
// helpKey: ifc.clusters
export default async function ClustersPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<Filters> }) {
  const { district } = await params;
  const s = await requireIfc(district);
  return <Suspense fallback={<LoadingBlock />}><Clusters s={s} district={district} f={await searchParams} /></Suspense>;
}

async function Clusters({ s, district, f }: { s: IfcSession; district: string; f: Filters }) {
  const [t, tc, locale, rows] = await Promise.all([getTranslations('ifc'), getTranslations('chc'), getLocale(), listClusters(s.be, district)]);
  const root = `/d/${district}/ifc`;
  const canEdit = s.permissions.has(IFC_PERMISSIONS.update);
  const mandals = [...new Map(rows.map((r) => [r.geo_unit_id, placeName(locale, r.mandal_name_en, r.mandal_name_te)])).entries()]
    .sort((a, b) => a[1].localeCompare(b[1], locale));
  const fpoText = (r: (typeof rows)[number]) => (!r.linked_fpo_institution_id ? tc('shared.notLinked')
    : r.linked_fpo_name_en ? placeName(locale, r.linked_fpo_name_en, r.linked_fpo_name_te) : tc('shared.link.notVisible'));

  const items: CollectionItem[] = rows.map((r) => {
    const name = placeName(locale, r.name_en, r.name_te);
    const lsc = r.lsc_status ?? 'not_started';
    const households = r.target_households && r.covered_households !== null ? (r.covered_households / r.target_households) * 100 : null;
    return {
      id: r.id,
      group: r.geo_unit_id,
      search: [r.cluster_code, r.name_en, r.name_te ?? '', r.linked_fpo_name_en ?? ''].join(' '),
      facets: { phase: r.phase, lsc, fpo: r.linked_fpo_institution_id ? 'linked' : 'not_linked', trust: r.trust_level },
      sort: { name, households, progress: r.quarter_lines === 0 ? null : r.quarter_progress },
      card: (
        <ColCard testId="cluster-card" data={{ phase: r.phase, lsc, trust: r.trust_level }} title={name} href={`${root}/clusters/${r.id}`}
          titleNote={r.cluster_code} tone={LSC_TONE[lsc]}
          chips={<><ColChip tone="info">{t(`vocab.phase.${r.phase}`)}</ColChip><TrustChip level={r.trust_level} label={tc(`shared.trust.${r.trust_level}`)} /></>}
          meta={<>
            <span>{t('cluster.fields.mandal')}: {placeName(locale, r.mandal_name_en, r.mandal_name_te)}</span>
            <span>{t('cluster.fields.fpo')}: {fpoText(r)}</span>
          </>}
          value={`${num(locale, r.covered_households)} / ${num(locale, r.target_households)}`}
          valueNote={t('clusters.householdsCol')}
          progress={households === null ? null : { pct: households, label: `${Math.round(households)}%` }}
          footer={<>
            <ColChip tone={LSC_TONE[lsc]}>{t('lsc.fields.status')}: {t(`vocab.lscStatus.${lsc}`)}</ColChip>
            <span>{t('clusters.quarterCol')}: <b className="tabular">{r.quarter_lines === 0 ? '—' : percent(locale, r.quarter_progress)}</b></span>
          </>}
          actions={canEdit ? (
            <ColAction href={`${root}/clusters/${r.id}/edit`} testId="cluster-edit" label={tc('shared.editLabel', { title: name })}>{tc('shared.edit')}</ColAction>
          ) : null} />
      ),
      row: (
        <tr>
          <td>
            <Link href={`${root}/clusters/${r.id}`} className="link font-medium">{name}</Link>
            <span className="block text-xs text-muted">{r.cluster_code}</span>
          </td>
          <td>{t(`vocab.phase.${r.phase}`)}</td>
          <td>{placeName(locale, r.mandal_name_en, r.mandal_name_te)}</td>
          <td className="tabular">{num(locale, r.covered_households)} / {num(locale, r.target_households)}</td>
          <td><span className="pill" data-tone={lsc === 'operational' ? 'ok' : lsc === 'premises_identified' ? 'warn' : 'bad'}>{t(`vocab.lscStatus.${lsc}`)}</span></td>
          <td className="tabular">{r.quarter_lines === 0 ? '—' : percent(locale, r.quarter_progress)}</td>
          <td className="text-sm text-muted">{fpoText(r)}</td>
          <td><TrustChip level={r.trust_level} label={tc(`shared.trust.${r.trust_level}`)} /></td>
          {canEdit ? <td><Link href={`${root}/clusters/${r.id}/edit`} className="btn btn-ghost btn-sm" aria-label={tc('shared.editLabel', { title: name })}>{tc('shared.edit')}</Link></td> : null}
        </tr>
      ),
    };
  });

  const groups = mandals.map(([id, title]) => {
    const inGroup = rows.filter((r) => r.geo_unit_id === id);
    return {
      id,
      title,
      subtitle: t('clusters.groupSub', { n: inGroup.length, operational: inGroup.filter((r) => r.lsc_status === 'operational').length }),
      summary: (
        <ColDistribution label={t('clusters.byLsc', { group: title })}
          parts={LSC_STATUSES.map((st) => ({ label: t(`vocab.lscStatus.${st}`), n: inGroup.filter((r) => (r.lsc_status ?? 'not_started') === st).length, tone: LSC_TONE[st] ?? 'muted' }))} />
      ),
    };
  });
  const initialSelection: Record<string, string[]> = {
    ...(f.phase && (IFC_PHASES as readonly string[]).includes(f.phase) ? { phase: [f.phase] } : {}),
    ...(f.lsc && (LSC_STATUSES as readonly string[]).includes(f.lsc) ? { lsc: [f.lsc] } : {}),
  };
  const openGroups = f.mandal && mandals.some(([id]) => id === f.mandal) ? [f.mandal]
    : groups.length <= 3 || Object.keys(initialSelection).length > 0 ? 'all' as const : 'first' as const;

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
      <Collection id="ifc-clusters" testId="cluster-table" label={t('clusters.title')} level={2}
        groups={groups} items={items} pageSize={12} open={openGroups} initialSelection={initialSelection} initialQuery={typeof f.q === 'string' ? f.q.slice(0, 100) : ''}
        columns={[
          { label: t('cluster.fields.name') }, { label: t('cluster.fields.phase') }, { label: t('cluster.fields.mandal') },
          { label: t('clusters.householdsCol') }, { label: t('lsc.fields.status') }, { label: t('clusters.quarterCol') },
          { label: t('cluster.fields.fpo') }, { label: tc('shared.trustLabel') }, ...(canEdit ? [{ label: tc('shared.actions') }] : []),
        ]}
        sorts={[
          { id: 'name', label: t('clusters.sort.name'), key: 'name', dir: 'asc' },
          { id: 'progress', label: t('clusters.sort.progress'), key: 'progress', dir: 'asc' },
          { id: 'households', label: t('clusters.sort.households'), key: 'households', dir: 'asc' },
        ]}
        facets={[
          { id: 'phase', label: t('cluster.fields.phase'), options: IFC_PHASES.map((v) => ({ value: v, label: t(`vocab.phase.${v}`) })) },
          { id: 'lsc', label: t('lsc.fields.status'), options: LSC_STATUSES.map((v) => ({ value: v, label: t(`vocab.lscStatus.${v}`) })) },
          { id: 'fpo', label: t('cluster.fields.fpo'), options: [
            { value: 'linked', label: tc('shared.linked') }, { value: 'not_linked', label: tc('shared.notLinked') },
          ] },
          { id: 'trust', label: tc('shared.trustLabel'), options: (['reported', 'verified'] as const).map((v) => ({ value: v, label: tc(`shared.trust.${v}`) })) },
        ]}
        stats={<ColStats items={[
          { label: t('clusters.title'), value: num(locale, rows.length) },
          { label: t('vocab.lscStatus.operational'), value: num(locale, rows.filter((r) => r.lsc_status === 'operational').length) },
        ]} />}
        empty={<EmptyState title={t('clusters.empty')}><p>{t('clusters.emptyHint')}</p></EmptyState>} />
    </div>
  );
}
