import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import {
  COMPLETENESS_FILTERS, INSTITUTION_STATUSES, REGISTRY_TRUST_LEVELS, typeLabel, typePlural, typeShort, type InstListRow, type InstType,
} from '@serp/db/institutions';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColDistribution, type Tone } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { CompletenessBar, StatusPill, TrustPill } from '@/components/institutions/chips';
import { formatDay, localName } from '@/lib/names';
import { listFilters, PAGE_SIZE, type ListFilters } from '@/lib/institutions-forms';
import { completenessTone, INST_PERMISSIONS } from '@/lib/institutions-view';
import { districtGeo } from '@/server/data';
import { listInstitutions, requireInstitutions, type InstitutionsSession } from '@/server/institutions';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('institutions'))('title') };
}

/**
 * One list per configured type, with filters (mandal, status, completeness, verification, search) and paging on the server.
 * Each page of records is shown as cards grouped by mandal (collection pattern) with a cards / table toggle, and *Edit* for
 * holders of inst.institution.update (the database decides the record's scope again). RLS: own area only.
 */
// helpKey: institutions.registry
export default async function InstitutionListPage({ params, searchParams }: {
  params: Promise<{ district: string; type: string }>; searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const { district, type } = await params;
  const s = await requireInstitutions(district);
  const ty = s.types.find((x) => x.code === type);
  if (!ty) notFound();
  const filters = listFilters(await searchParams);
  return <Suspense fallback={<LoadingBlock />}><List s={s} district={district} ty={ty} filters={filters} /></Suspense>;
}

async function List({ s, district, ty, filters }: { s: InstitutionsSession; district: string; ty: InstType; filters: ListFilters }) {
  const offset = (filters.page - 1) * PAGE_SIZE;
  // One round: translations, the page of records and the mandal list are independent.
  const [t, locale, rows, geo] = await Promise.all([
    getTranslations('institutions'), getLocale(),
    listInstitutions(s.be, district, ty.code, filters, PAGE_SIZE, offset),
    districtGeo(s.be, district, null),
  ]);
  const mandals = geo.filter((g) => g.level === 'mandal');
  const total = rows[0]?.total_count ?? 0;
  const fmt = new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN');
  const root = `/d/${district}/institutions`;
  const plural = typePlural(ty, locale);
  const districtName = localName(locale, s.overview.district.name_en, s.overview.district.name_te);
  const filtered = Boolean(filters.q || filters.mandal || filters.status || filters.completeness || filters.trust);
  const hasParents = ty.parent_types.length > 0;
  const promoted = ty.parent_types.some((p) => p.link_kind === 'promoted_by');
  const pageHref = (page: number) => {
    const q = new URLSearchParams();
    for (const [k, v] of Object.entries({ q: filters.q, mandal: filters.mandal, status: filters.status, completeness: filters.completeness, trust: filters.trust })) {
      if (v) q.set(k, v);
    }
    if (page > 1) q.set('page', String(page));
    const qs = q.toString();
    return `${root}/list/${ty.code}${qs ? `?${qs}` : ''}`;
  };

  // Cards and table rows of this page, grouped by mandal (district-level records first). Counts only, never sums of values.
  const canEdit = s.permissions.has(INST_PERMISSIONS.update);
  const DISTRICT = '__district';
  const groupOf = (r: InstListRow) => (r.mandal_en ? `m:${r.mandal_en}` : DISTRICT);
  const parentText = (r: InstListRow) => (r.parent_id ? localName(locale, r.parent_name_en, r.parent_name_te) : null);
  const trustText = (r: InstListRow) => t(`trust.${r.trust_level === 'verified' ? 'verified' : 'reported'}`);
  const items: CollectionItem[] = rows.map((r) => {
    const name = localName(locale, r.name_en, r.name_te);
    const tone = completenessTone(r.profile_completeness, s.overview.threshold);
    const place = localName(locale, r.place_en, r.place_te);
    const parent = parentText(r);
    const members = r.members_count !== null ? fmt.format(r.members_count)
      : r.child_count > 0 ? t('list.childCount', { count: r.child_count }) : null;
    return {
      id: r.id,
      group: groupOf(r),
      sort: { name, completeness: r.profile_completeness, members: r.members_count ?? r.child_count },
      card: (
        <ColCard testId="inst-card" data={{ status: r.status, trust: r.trust_level }} title={name} href={`${root}/${r.id}`}
          titleNote={locale === 'te' && r.name_te ? r.name_en : null} lang="en"
          tone={r.status === 'active' ? 'ok' : r.status === 'dormant' ? 'warn' : 'bad'}
          chips={<><StatusPill status={r.status} label={t(`status.${r.status}`)} /><TrustPill level={r.trust_level} label={trustText(r)} /></>}
          meta={<>
            <span>{[r.official_code, place].filter(Boolean).join(' · ') || '—'}</span>
            {hasParents ? (
              <span>
                {promoted ? t('federation.kind.promoted_by') : t('federation.kind.member_of')}: {parent ?? '—'}
                {r.geo_mismatch ? ` · ${t('list.geoMismatch')}` : ''}
              </span>
            ) : null}
          </>}
          value={members}
          valueNote={r.members_count !== null
            ? [t('list.members'), r.members_as_of ? t('list.asOf', { date: formatDay(locale, r.members_as_of) }) : null].filter(Boolean).join(' · ')
            : null}
          progress={{ pct: r.profile_completeness, label: t('profileComplete', { pct: r.profile_completeness }), tone }}
          actions={canEdit ? <ColAction href={`${root}/${r.id}/edit`} testId="inst-edit">{t('record.edit')}</ColAction> : null} />
      ),
      row: (
        <tr>
          <td className="tabular whitespace-nowrap text-muted">{r.official_code ?? '—'}</td>
          <td>
            <Link href={`${root}/${r.id}`} className="link font-medium">{name}</Link>
            {locale === 'te' && r.name_te ? <span className="block text-xs text-muted" lang="en">{r.name_en}</span> : null}
          </td>
          <td>
            {place}
            {r.mandal_en && r.geo_level !== 'mandal' ? <span className="block text-xs text-muted">{localName(locale, r.mandal_en, r.mandal_te)}</span> : null}
          </td>
          {hasParents ? (
            <td>
              {parent ?? <span className="text-muted">—</span>}
              {r.geo_mismatch ? <span className="pill ml-1" data-tone="warn">{t('list.geoMismatch')}</span> : null}
            </td>
          ) : null}
          <td className="tabular text-right">
            {r.members_count !== null ? (
              <>
                {fmt.format(r.members_count)}
                {r.members_as_of ? <span className="block text-xs text-muted">{t('list.asOf', { date: formatDay(locale, r.members_as_of) })}</span> : null}
              </>
            ) : r.child_count > 0 ? t('list.childCount', { count: r.child_count }) : <span className="text-muted">—</span>}
          </td>
          <td className="min-w-32">
            <CompletenessBar pct={r.profile_completeness} tone={tone} label={t('profileComplete', { pct: r.profile_completeness })} />
          </td>
          <td><TrustPill level={r.trust_level} label={trustText(r)} /></td>
          <td><StatusPill status={r.status} label={t(`status.${r.status}`)} /></td>
          {canEdit ? <td><Link href={`${root}/${r.id}/edit`} className="btn btn-ghost btn-sm">{t('record.edit')}</Link></td> : null}
        </tr>
      ),
    };
  });
  const groupIds = [DISTRICT, ...new Set(rows.filter((r) => r.mandal_en).map(groupOf))].filter((id) => rows.some((r) => groupOf(r) === id));
  const groups = groupIds.map((id) => {
    const inGroup = rows.filter((r) => groupOf(r) === id);
    const first = inGroup[0];
    const title = id === DISTRICT ? t('list.districtLevel') : localName(locale, first?.mandal_en ?? null, first?.mandal_te ?? null);
    return {
      id,
      title,
      subtitle: t('list.groupSub', { n: inGroup.length, active: inGroup.filter((r) => r.status === 'active').length }),
      summary: (
        <ColDistribution label={t('list.byStatus', { group: title })}
          parts={INSTITUTION_STATUSES.map((st) => ({
            label: t(`status.${st}`), n: inGroup.filter((r) => r.status === st).length,
            tone: (st === 'active' ? 'ok' : st === 'dormant' ? 'warn' : st === 'dissolved' ? 'bad' : 'muted') as Tone,
          }))} />
      ),
    };
  });
  const columns = [
    { label: t('list.code') }, { label: t('list.name') }, { label: t('list.place') },
    ...(hasParents ? [{ label: promoted ? t('federation.kind.promoted_by') : t('federation.kind.member_of') }] : []),
    { label: t('list.members'), className: 'text-right' }, { label: t('list.profile') }, { label: t('list.trustCol') }, { label: t('list.statusCol') },
    ...(canEdit ? [{ label: t('list.actions') }] : []),
  ];

  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{plural}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('list.intro', { type: typeLabel(ty, locale), district: districtName })}</p>
        </div>
        <div className="flex flex-wrap gap-2">
          {s.overview.can.import
            ? <Link href={`/d/${district}/exchange/new?template=inst.${ty.code}`} className="btn btn-ghost"><Icon name="upload" />{t('import')}</Link> : null}
          {s.permissions.has(INST_PERMISSIONS.create)
            ? <Link href={`${root}/new?type=${ty.code}`} className="btn btn-primary"><Icon name="plus" />{t('addType', { type: typeShort(ty, locale) })}</Link> : null}
        </div>
      </div>

      <form method="get" className="card filter-bar p-3" aria-label={t('list.filtersLabel')} role="search">
        <div className="grid gap-1">
          <label htmlFor="f-q" className="text-xs font-semibold text-muted">{t('list.search')}</label>
          <input id="f-q" name="q" className="input" defaultValue={filters.q ?? ''} maxLength={100} />
        </div>
        <div className="grid gap-1">
          <label htmlFor="f-mandal" className="text-xs font-semibold text-muted">{t('list.mandal')}</label>
          <select id="f-mandal" name="mandal" className="input" defaultValue={filters.mandal ?? ''}>
            <option value="">{t('list.allMandals')}</option>
            {mandals.map((m) => <option key={m.id} value={m.id}>{localName(locale, m.name_en, m.name_te)}</option>)}
          </select>
        </div>
        <div className="grid gap-1">
          <label htmlFor="f-status" className="text-xs font-semibold text-muted">{t('list.status')}</label>
          <select id="f-status" name="status" className="input" defaultValue={filters.status ?? ''}>
            <option value="">{t('list.allStatuses')}</option>
            {INSTITUTION_STATUSES.map((st) => <option key={st} value={st}>{t(`status.${st}`)}</option>)}
          </select>
        </div>
        <div className="grid gap-1">
          <label htmlFor="f-completeness" className="text-xs font-semibold text-muted">{t('list.completeness')}</label>
          <select id="f-completeness" name="completeness" className="input" defaultValue={filters.completeness ?? ''}>
            <option value="">{t('list.anyCompleteness')}</option>
            {COMPLETENESS_FILTERS.map((c) => <option key={c} value={c}>{t(`completeness.${c}`, { threshold: s.overview.threshold })}</option>)}
          </select>
        </div>
        <div className="grid gap-1">
          <label htmlFor="f-trust" className="text-xs font-semibold text-muted">{t('list.trust')}</label>
          <select id="f-trust" name="trust" className="input" defaultValue={filters.trust ?? ''}>
            <option value="">{t('list.anyTrust')}</option>
            {REGISTRY_TRUST_LEVELS.map((l) => <option key={l} value={l}>{t(`trust.${l}`)}</option>)}
          </select>
        </div>
        <div className="flex items-end gap-2">
          <button type="submit" className="btn btn-primary">{t('list.apply')}</button>
          {filtered ? <Link href={`${root}/list/${ty.code}`} className="btn btn-ghost">{t('list.clear')}</Link> : null}
        </div>
      </form>

      {rows.length === 0 ? (
        filtered ? (
          <EmptyState title={t('list.emptyFiltered')}><p>{t('list.emptyFilteredBody')}</p></EmptyState>
        ) : (
          <EmptyState title={t('list.empty', { type: plural })}>
            <p>{t('emptyBody', { district: districtName })}</p>
          </EmptyState>
        )
      ) : (
        <>
          {/* This page's records as cards grouped by mandal (collection pattern). The search and filters above stay on the
              server (the register can be large and is paged), so the collection only groups, sorts and switches the view. */}
          <Collection id={`inst-${ty.code}`} testId="inst-table" label={plural} level={2} search={false}
            groups={groups} items={items} columns={columns} pageSize={12} open="all"
            sorts={[
              { id: 'name', label: t('list.sortName'), key: 'name', dir: 'asc' },
              { id: 'completeness', label: t('list.sortCompleteness'), key: 'completeness', dir: 'asc' },
              { id: 'members', label: t('list.sortMembers'), key: 'members', dir: 'desc' },
            ]} />
          <nav aria-label={t('list.pagination')} className="flex flex-wrap items-center justify-between gap-3 text-sm">
            <p className="text-muted" data-testid="list-count">
              {t('list.showing', { from: fmt.format(offset + 1), to: fmt.format(offset + rows.length), total: fmt.format(total) })}
            </p>
            <div className="flex gap-2">
              {filters.page > 1 ? <Link href={pageHref(filters.page - 1)} className="btn btn-ghost btn-sm">{t('list.previous')}</Link> : null}
              {offset + rows.length < total ? <Link href={pageHref(filters.page + 1)} className="btn btn-ghost btn-sm">{t('list.next')}</Link> : null}
            </div>
          </nav>
        </>
      )}
    </div>
  );
}
