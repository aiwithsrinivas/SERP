import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { COMPLETENESS_FILTERS, INSTITUTION_STATUSES, REGISTRY_TRUST_LEVELS, typeLabel, typePlural, typeShort, type InstType } from '@serp/db/institutions';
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

/** One list per configured type, with filters (mandal, status, completeness, verification, search) and paging. RLS: own area only. */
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
  const [t, locale] = await Promise.all([getTranslations('institutions'), getLocale()]);
  const offset = (filters.page - 1) * PAGE_SIZE;
  const [rows, geo] = await Promise.all([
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
          <div className="card table-wrap" tabIndex={0} role="region" aria-label={plural}>
            <table className="data-table" data-testid="inst-table">
              <caption className="sr-only">{plural}</caption>
              <thead>
                <tr>
                  <th scope="col">{t('list.code')}</th>
                  <th scope="col">{t('list.name')}</th>
                  <th scope="col">{t('list.place')}</th>
                  {hasParents ? <th scope="col">{promoted ? t('federation.kind.promoted_by') : t('federation.kind.member_of')}</th> : null}
                  <th scope="col" className="text-right">{t('list.members')}</th>
                  <th scope="col">{t('list.profile')}</th>
                  <th scope="col">{t('list.trustCol')}</th>
                  <th scope="col">{t('list.statusCol')}</th>
                </tr>
              </thead>
              <tbody>
                {rows.map((r) => (
                  <tr key={r.id}>
                    <td className="tabular whitespace-nowrap text-muted">{r.official_code ?? '—'}</td>
                    <td>
                      <Link href={`${root}/${r.id}`} className="link font-medium">{localName(locale, r.name_en, r.name_te)}</Link>
                      {locale === 'te' && r.name_te ? <span className="block text-xs text-muted" lang="en">{r.name_en}</span> : null}
                    </td>
                    <td>
                      {localName(locale, r.place_en, r.place_te)}
                      {r.mandal_en && r.geo_level !== 'mandal' ? <span className="block text-xs text-muted">{localName(locale, r.mandal_en, r.mandal_te)}</span> : null}
                    </td>
                    {hasParents ? (
                      <td>
                        {r.parent_id ? localName(locale, r.parent_name_en, r.parent_name_te) : <span className="text-muted">—</span>}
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
                      <CompletenessBar pct={r.profile_completeness} tone={completenessTone(r.profile_completeness, s.overview.threshold)}
                        label={t('profileComplete', { pct: r.profile_completeness })} />
                    </td>
                    <td><TrustPill level={r.trust_level} label={t(`trust.${r.trust_level === 'verified' ? 'verified' : 'reported'}`)} /></td>
                    <td><StatusPill status={r.status} label={t(`status.${r.status}`)} /></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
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
