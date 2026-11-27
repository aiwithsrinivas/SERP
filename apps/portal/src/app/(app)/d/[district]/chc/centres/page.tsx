import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { CENTRE_STATUSES } from '@serp/db/chc';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColChip, ColDistribution, ColStats, type Tone } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { TrustChip } from '@/components/agri/trust-chip';
import { CHC_PERMISSIONS, num, placeName, rupees } from '@/lib/agri-view';
import { listCentres, requireChc, type ChcSession } from '@/server/chc';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('chc'))('centres.title') };
}

type Filters = { q?: string; mandal?: string; status?: string; equipment?: string };

const STATUS_TONE: Record<string, Tone> = { operational: 'ok', proposed: 'info', not_operational: 'warn', closed: 'bad' };
const NO_MANDAL = '__none';

/**
 * Centre list as cards grouped by mandal (collection pattern): search by name or village, chips for status, equipment
 * (some not working) and trust level, sort, cards / table. Every centre the user can see is loaded (RLS: an APM sees
 * the centres of their mandal only), so filtering happens in the browser; `?mandal=` and `?status=` from the overview
 * preselect a chip. *Edit* for holders of chc.centre.update (the database decides again).
 */
// helpKey: chc.centres
export default async function CentresPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<Filters> }) {
  const { district } = await params;
  const s = await requireChc(district);
  return <Suspense fallback={<LoadingBlock />}><Centres s={s} district={district} f={await searchParams} /></Suspense>;
}

async function Centres({ s, district, f }: { s: ChcSession; district: string; f: Filters }) {
  const [t, locale, rows] = await Promise.all([getTranslations('chc'), getLocale(), listCentres(s.be, district)]);
  const root = `/d/${district}/chc`;
  const canEdit = s.permissions.has(CHC_PERMISSIONS.update);
  const mandals = [...new Map(rows.filter((r) => r.mandal_id).map((r) => [r.mandal_id!, placeName(locale, r.mandal_name_en, r.mandal_name_te)])).entries()]
    .sort((a, b) => a[1].localeCompare(b[1], locale));
  const groupOf = (r: (typeof rows)[number]) => r.mandal_id ?? NO_MANDAL;
  const someNotWorking = (r: (typeof rows)[number]) => r.equipment_working < r.equipment_total;

  const items: CollectionItem[] = rows.map((r) => {
    const name = placeName(locale, r.name_en, r.name_te);
    const village = r.place_level === 'village' ? placeName(locale, r.place_name_en, r.place_name_te) : null;
    const mandal = placeName(locale, r.mandal_name_en, r.mandal_name_te) || '—';
    const pct = r.equipment_total > 0 ? (r.equipment_working / r.equipment_total) * 100 : null;
    return {
      id: r.id,
      group: groupOf(r),
      search: [r.name_en, r.name_te ?? '', r.place_name_en ?? '', r.place_name_te ?? '', mandal].join(' '),
      facets: { status: r.status, equipment: someNotWorking(r) ? 'not_working' : 'all_working', trust: r.trust_level, mandal: groupOf(r) },
      sort: { name, working: pct, revenue: r.revenue_year, hires: r.hires_month },
      card: (
        <ColCard testId="centre-card" data={{ status: r.status, trust: r.trust_level }} title={name} href={`${root}/centres/${r.id}`}
          titleNote={village} tone={STATUS_TONE[r.status]}
          chips={<><ColChip tone={STATUS_TONE[r.status]}>{t(`vocab.status.${r.status}`)}</ColChip><TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></>}
          meta={<span>{t('fields.mandal')}: {mandal}</span>}
          value={t('centres.workingOf', { working: num(locale, r.equipment_working), total: num(locale, r.equipment_total) })}
          valueNote={t('centres.equipmentWorking')}
          progress={pct === null ? null : { pct, label: `${Math.round(pct)}%`, tone: someNotWorking(r) ? 'warn' : 'ok' }}
          footer={<span>{t('centres.hiresMonth')}: <b className="tabular">{num(locale, r.hires_month)}</b> · {t('centres.revenueYear')}: <b className="tabular">{rupees(locale, r.revenue_year)}</b></span>}
          actions={canEdit ? (
            <ColAction href={`${root}/centres/${r.id}/edit`} testId="centre-edit" label={t('shared.editLabel', { title: name })}>{t('shared.edit')}</ColAction>
          ) : null} />
      ),
      row: (
        <tr>
          <td>
            <Link href={`${root}/centres/${r.id}`} className="link font-medium">{name}</Link>
            {village ? <span className="block text-xs text-muted">{village}</span> : null}
          </td>
          <td>{mandal}</td>
          <td>{t(`vocab.status.${r.status}`)}</td>
          <td className="tabular">{t('centres.workingOf', { working: num(locale, r.equipment_working), total: num(locale, r.equipment_total) })}</td>
          <td className="tabular">{num(locale, r.hires_month)}</td>
          <td className="tabular">{rupees(locale, r.revenue_year)}</td>
          <td><TrustChip level={r.trust_level} label={t(`shared.trust.${r.trust_level}`)} /></td>
          {canEdit ? <td><Link href={`${root}/centres/${r.id}/edit`} className="btn btn-ghost btn-sm" aria-label={t('shared.editLabel', { title: name })}>{t('shared.edit')}</Link></td> : null}
        </tr>
      ),
    };
  });

  const groupIds = [...mandals.map(([id]) => id), NO_MANDAL].filter((id) => rows.some((r) => groupOf(r) === id));
  const groups = groupIds.map((id) => {
    const inGroup = rows.filter((r) => groupOf(r) === id);
    const title = id === NO_MANDAL ? t('centres.districtLevel') : (mandals.find(([m]) => m === id)?.[1] ?? '—');
    return {
      id,
      title,
      subtitle: t('centres.groupSub', {
        n: inGroup.length, working: num(locale, inGroup.reduce((a, r) => a + r.equipment_working, 0)),
        total: num(locale, inGroup.reduce((a, r) => a + r.equipment_total, 0)),
      }),
      summary: (
        <ColDistribution label={t('centres.byStatus', { group: title })}
          parts={CENTRE_STATUSES.map((st) => ({ label: t(`vocab.status.${st}`), n: inGroup.filter((r) => r.status === st).length, tone: STATUS_TONE[st] ?? 'muted' }))} />
      ),
    };
  });
  const initialSelection: Record<string, string[]> = {
    ...(f.mandal && mandals.some(([id]) => id === f.mandal) ? { mandal: [f.mandal] } : {}),
    ...(f.status && (CENTRE_STATUSES as readonly string[]).includes(f.status) ? { status: [f.status] } : {}),
    ...(f.equipment === 'not_working' ? { equipment: ['not_working'] } : {}),
  };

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
      <Collection id="chc-centres" testId="centre-table" label={t('centres.title')} level={2}
        groups={groups} items={items} pageSize={12} open={groups.length <= 3 || Object.keys(initialSelection).length > 0 ? 'all' : 'first'}
        initialSelection={initialSelection} initialQuery={typeof f.q === 'string' ? f.q.slice(0, 100) : ''}
        columns={[
          { label: t('centre.fields.name') }, { label: t('fields.mandal') }, { label: t('centre.fields.status') },
          { label: t('centres.equipmentCol') }, { label: t('centres.hiresMonth') }, { label: t('centres.revenueYear') },
          { label: t('shared.trustLabel') }, ...(canEdit ? [{ label: t('shared.actions') }] : []),
        ]}
        sorts={[
          { id: 'name', label: t('centres.sort.name'), key: 'name', dir: 'asc' },
          { id: 'working', label: t('centres.sort.working'), key: 'working', dir: 'asc' },
          { id: 'revenue', label: t('centres.sort.revenue'), key: 'revenue', dir: 'desc' },
          { id: 'hires', label: t('centres.sort.hires'), key: 'hires', dir: 'desc' },
        ]}
        facets={[
          { id: 'status', label: t('centre.fields.status'), options: CENTRE_STATUSES.map((v) => ({ value: v, label: t(`vocab.status.${v}`) })) },
          { id: 'equipment', label: t('overview.equipment'), options: [
            { value: 'not_working', label: t('filters.someNotWorking') }, { value: 'all_working', label: t('centres.allWorking') },
          ] },
          { id: 'trust', label: t('shared.trustLabel'), options: (['reported', 'verified'] as const).map((v) => ({ value: v, label: t(`shared.trust.${v}`) })) },
          ...(mandals.length > 1 ? [{ id: 'mandal', label: t('fields.mandal'), options: mandals.map(([value, label]) => ({ value, label })) }] : []),
        ]}
        stats={<ColStats items={[
          { label: t('overview.centres'), value: num(locale, rows.length) },
          { label: t('vocab.status.operational'), value: num(locale, rows.filter((r) => r.status === 'operational').length) },
          { label: t('filters.someNotWorking'), value: num(locale, rows.filter(someNotWorking).length) },
        ]} />}
        empty={<EmptyState title={t('centres.empty')}><p>{t('centres.emptyHint')}</p></EmptyState>} />
    </div>
  );
}
