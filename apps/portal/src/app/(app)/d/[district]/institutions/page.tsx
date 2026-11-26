import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { typeLabel, typePlural, typeShort } from '@serp/db/institutions';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { CompletenessBar } from '@/components/institutions/chips';
import { formatDay, localName } from '@/lib/names';
import { averageCompleteness, completenessTone, federationChain, INST_PERMISSIONS, totalRecords, typeCount } from '@/lib/institutions-view';
import { requireInstitutions, type InstitutionsSession } from '@/server/institutions';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('institutions'))('title') };
}

/** Overview: the federation pyramid with counts, producer organisations, record health and data-quality flags, by mandal. */
// helpKey: institutions.registry
export default async function InstitutionsOverviewPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireInstitutions(district);
  return <Suspense fallback={<LoadingBlock />}><Overview s={s} district={district} /></Suspense>;
}

async function Overview({ s, district }: { s: InstitutionsSession; district: string }) {
  const [t, locale] = await Promise.all([getTranslations('institutions'), getLocale()]);
  const o = s.overview;
  const fmt = new Intl.NumberFormat(locale === 'te' ? 'te-IN' : 'en-IN');
  const root = `/d/${district}/institutions`;
  const districtName = localName(locale, o.district.name_en, o.district.name_te);
  const { chain, others } = federationChain(s.types);
  const total = totalRecords(o);
  const avg = averageCompleteness(o);
  const membersType = s.types.find((ty) => ty.details_kind === 'shg');
  const canAdd = s.permissions.has(INST_PERMISSIONS.create);
  const mandalTypes = [...chain, ...others];
  const widths = chain.map((_, i) => 34 + Math.round((i * 60) / Math.max(chain.length, 1)));

  return (
    <div className="grid gap-5">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('intro', { district: districtName })}</p>
        </div>
        <div className="flex flex-wrap gap-2">
          {o.can.import ? <Link href={`/d/${district}/exchange/new`} className="btn btn-ghost"><Icon name="upload" />{t('import')}</Link> : null}
          {canAdd ? <Link href={`${root}/new`} className="btn btn-primary"><Icon name="plus" />{t('add')}</Link> : null}
        </div>
      </div>

      {total === 0 ? (
        <EmptyState title={t('emptyTitle')}>
          <p>{t('emptyBody', { district: districtName })}</p>
          {o.can.import_read ? <p className="mt-3"><Link href={`/d/${district}/exchange`} className="link">{t('openExchange')}</Link></p> : null}
        </EmptyState>
      ) : null}

      <div className="inst-grid">
        <section className="card grid gap-4 p-4" aria-labelledby="pyramid-title">
          <div>
            <h2 id="pyramid-title" className="font-semibold">{t('overview.structureTitle')}</h2>
            <p className="text-xs text-muted">{t('overview.structureSub', { chain: [...chain].reverse().map((ty) => typeLabel(ty, locale)).join(' → ') })}</p>
          </div>
          <ol className="pyr-wrap" data-testid="pyramid">
            {chain.map((ty, i) => {
              const c = typeCount(o, ty.code);
              return (
                <li key={ty.code} style={{ width: `${widths[i]}%` }}>
                  <Link href={`${root}/list/${ty.code}`} className="pyr" data-tone={i}>
                    <span className="pyr-n tabular">{fmt.format(c?.total ?? 0)}</span>
                    <span className="pyr-l">{typePlural(ty, locale)}</span>
                    <span className="sr-only">{t('overview.openList')}</span>
                  </Link>
                </li>
              );
            })}
            {membersType ? (
              <li style={{ width: '96%' }}>
                <div className="pyr pyr-static" data-tone={chain.length}>
                  <span className="pyr-n tabular">{o.members.shg_with_count > 0 ? fmt.format(o.members.shg_members) : '—'}</span>
                  <span className="pyr-l">{t('overview.membersBar', { type: typePlural(membersType, locale) })}</span>
                  <span className="pyr-note">
                    {o.members.shg_with_count > 0
                      ? t('overview.membersNote', { count: o.members.shg_with_count, date: formatDay(locale, o.members.shg_latest_as_of) })
                      : t('overview.membersNone')}
                  </span>
                </div>
              </li>
            ) : null}
          </ol>
          {others.length > 0 ? (
            <div className="grid gap-2">
              <h3 className="text-sm font-semibold">{t('overview.producersTitle')}</h3>
              <ul className="flex flex-wrap gap-2">
                {others.map((ty) => (
                  <li key={ty.code}>
                    <Link href={`${root}/list/${ty.code}`} className="pyr pyr-chip">
                      <span className="pyr-n tabular">{fmt.format(typeCount(o, ty.code)?.total ?? 0)}</span>
                      <span className="pyr-l">{typePlural(ty, locale)}</span>
                    </Link>
                  </li>
                ))}
              </ul>
              {o.members.fpo_with_count > 0 ? (
                <p className="text-xs text-muted">{t('overview.shareholdersNote', { total: fmt.format(o.members.fpo_shareholders), count: o.members.fpo_with_count })}</p>
              ) : null}
            </div>
          ) : null}
        </section>

        <section className="card grid content-start gap-3 p-4" aria-labelledby="health-title">
          <div>
            <h2 id="health-title" className="font-semibold">{t('overview.healthTitle')}</h2>
            <p className="text-xs text-muted">{t('overview.healthNote', { district: districtName })}</p>
          </div>
          <dl className="grid gap-2" data-testid="health">
            {([
              ['avgCompleteness', avg === null ? '—' : `${avg}%`],
              ['belowThreshold', fmt.format(o.flags.low_completeness)],
              ['unverified', fmt.format(o.flags.unverified)],
              ['noCode', fmt.format(o.flags.no_code)],
              ['noParent', fmt.format(o.flags.no_parent)],
              ['duplicates', fmt.format(o.flags.duplicates)],
              ['geoMismatch', fmt.format(o.flags.geo_mismatch)],
            ] as const).map(([k, v]) => (
              <div key={k} className="mini">
                <dt>{t(`overview.${k}`, { threshold: o.threshold })}</dt>
                <dd className="tabular">{v}</dd>
              </div>
            ))}
          </dl>
        </section>
      </div>

      <section className="grid gap-3" aria-labelledby="registers-title">
        <h2 id="registers-title" className="font-semibold">{t('overview.typesTitle')}</h2>
        <ul className="qa-grid">
          {s.types.map((ty) => {
            const c = typeCount(o, ty.code);
            return (
              <li key={ty.code}>
                <Link href={`${root}/list/${ty.code}`} className="qa">
                  <span className="badge">{typeShort(ty, locale)}</span>
                  <span className="grid flex-1 gap-0.5">
                    <span className="font-semibold">{typePlural(ty, locale)}</span>
                    <span className="text-xs text-muted">
                      {t('overview.records', { count: c?.total ?? 0 })}
                      {c && c.total > 0 ? ` · ${t('overview.verifiedCount', { count: c.verified })} · ${t('overview.avgShort', { pct: c.avg_completeness ?? 0 })}` : ''}
                    </span>
                  </span>
                  <Icon name="chevron" className="ic h-4 w-4" />
                </Link>
              </li>
            );
          })}
        </ul>
      </section>

      <section className="card" aria-labelledby="mandal-title">
        <div className="border-b border-border-subtle px-4 py-3">
          <h2 id="mandal-title" className="font-semibold">{t('overview.byMandalTitle')}</h2>
          <p className="text-xs text-muted">{t('overview.byMandalNote')}</p>
        </div>
        <div className="table-wrap" tabIndex={0} role="region" aria-labelledby="mandal-title">
          <table className="data-table" data-testid="mandal-table">
            <thead>
              <tr>
                <th scope="col">{t('overview.mandal')}</th>
                {mandalTypes.map((ty) => <th key={ty.code} scope="col" className="text-right"><abbr title={typePlural(ty, locale)}>{typeShort(ty, locale)}</abbr></th>)}
                <th scope="col" className="text-right">{t('overview.total')}</th>
                <th scope="col">{t('overview.avg')}</th>
                <th scope="col" className="text-right">{t('overview.low', { threshold: o.threshold })}</th>
              </tr>
            </thead>
            <tbody>
              {o.mandals.map((m) => (
                <tr key={m.id}>
                  <th scope="row" className="text-left font-medium normal-case tracking-normal text-fg">
                    {localName(locale, m.name_en, m.name_te)}
                  </th>
                  {mandalTypes.map((ty) => <td key={ty.code} className="tabular text-right">{fmt.format(m.counts[ty.code] ?? 0)}</td>)}
                  <td className="tabular text-right font-semibold">{fmt.format(m.total)}</td>
                  <td>{m.avg_completeness === null ? <span className="text-muted">—</span>
                    : <CompletenessBar pct={m.avg_completeness} tone={completenessTone(m.avg_completeness, o.threshold)}
                        label={t('profileComplete', { pct: m.avg_completeness })} />}</td>
                  <td className="tabular text-right">{fmt.format(m.low)}</td>
                </tr>
              ))}
              <tr>
                <th scope="row" className="text-left font-medium normal-case tracking-normal text-fg">{t('overview.districtLevel')}</th>
                {mandalTypes.map((ty) => <td key={ty.code} className="tabular text-right">{fmt.format(o.district_level.counts[ty.code] ?? 0)}</td>)}
                <td className="tabular text-right font-semibold">{fmt.format(Object.values(o.district_level.counts).reduce((a, b) => a + b, 0))}</td>
                <td />
                <td />
              </tr>
            </tbody>
          </table>
        </div>
      </section>
    </div>
  );
}
