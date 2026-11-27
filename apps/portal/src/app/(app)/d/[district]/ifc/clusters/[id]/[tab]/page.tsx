import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { Suspense, type ReactNode } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { IFC_TABS, quarterEnd, quarterMonths, quarterStart, shiftQuarter, type IfcTab, type TrustLevel } from '@serp/db/ifc';
import { Collection } from '@/components/collection/collection';
import { ColCard } from '@/components/collection/parts';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { RemoveButton, VerifyButton } from '@/components/agri/entry-actions';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { AgriHistory } from '@/components/agri/history-list';
import { ResultNotices } from '@/components/agri/result-notices';
import { TrustChip } from '@/components/agri/trust-chip';
import { todayIST } from '@/lib/agri-forms';
import { IFC_PERMISSIONS, canVerifyRow, monthLabel, num, percent, placeName, quarterParam, rupees } from '@/lib/agri-view';
import { formatDay } from '@/lib/names';
import {
  clusterHistory, clusterLsc, listAchievements, listLscServices, listPlan, requireIfc, type IfcSession,
} from '@/server/ifc';

const isTab = (v: string): v is IfcTab => (IFC_TABS as readonly string[]).includes(v);

export async function generateMetadata({ params }: { params: Promise<{ tab: string }> }): Promise<Metadata> {
  const { tab } = await params;
  const t = await getTranslations('ifc');
  return { title: isTab(tab) ? t(`record.tabs.${tab}`) : t('title') };
}

type Q = { saved?: string; done?: string; error?: string; q?: string };

/** One part of a cluster: action plan, achievements, LSC (with its service log) or history. */
// helpKey: ifc.clusters
export default async function ClusterTabPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string; tab: string }>; searchParams: Promise<Q>;
}) {
  const { district, id, tab } = await params;
  if (!isTab(tab)) notFound();
  const s = await requireIfc(district);
  const q = await searchParams;
  return (
    <div className="grid gap-5">
      <ResultNotices saved={q.saved} done={q.done} error={q.error} />
      <Suspense fallback={<LoadingBlock />}>
        {tab === 'plan' ? <Plan s={s} district={district} id={id} quarter={quarterParam(q.q) ?? quarterStart(todayIST())} />
          : tab === 'achievements' ? <Achievements s={s} district={district} id={id} />
            : tab === 'lsc' ? <Lsc s={s} district={district} id={id} />
              : <History s={s} district={district} id={id} />}
      </Suspense>
    </div>
  );
}

interface TabProps { s: IfcSession; district: string; id: string }

async function RowActions({ s, district, type, removeType, id, title, editHref, back, row, extra, inCard = false }: {
  s: IfcSession; district: string; type: 'plan_line' | 'achievement' | 'lsc_service'; removeType?: 'plan_line' | 'achievement' | 'lsc_service';
  id: string; title: string; editHref: string; back: string; row: { trust_level: TrustLevel; last_changed_by_me: boolean }; extra?: ReactNode;
  inCard?: boolean;
}) {
  const tc = await getTranslations('chc');
  const canUpdate = s.permissions.has(IFC_PERMISSIONS.update);
  const parts: ReactNode[] = [];
  if (canUpdate) parts.push(<Link key="e" href={editHref} className={inCard ? 'col-act col-act-primary' : 'btn btn-ghost btn-sm'} aria-label={tc('shared.editLabel', { title })}>{tc('shared.edit')}</Link>);
  if (extra) parts.push(<span key="x">{extra}</span>);
  if (canVerifyRow(s.permissions, IFC_PERMISSIONS.verify, row)) {
    parts.push(<VerifyButton key="v" module="ifc" district={district} itemType={type} id={id} back={back} title={title} />);
  }
  if (canUpdate && removeType) parts.push(<RemoveButton key="r" module="ifc" district={district} itemType={removeType} id={id} back={back} title={title} />);
  if (inCard) return parts.length ? <>{parts}</> : null;
  return parts.length ? <div className="row-actions">{parts}</div> : <span className="text-xs text-muted">—</span>;
}

async function Plan({ s, district, id, quarter }: TabProps & { quarter: string }) {
  const [t, tc, locale, lines] = await Promise.all([
    getTranslations('ifc'), getTranslations('chc'), getLocale(), listPlan(s.be, district, id, quarter, quarterEnd(quarter)),
  ]);
  const base = `/d/${district}/ifc/clusters/${id}/plan`;
  const months = quarterMonths(quarter);
  const canUpdate = s.permissions.has(IFC_PERMISSIONS.update);
  const activity = (l: (typeof lines)[number]) => placeName(locale, l.activity_en, l.activity_te);
  // One grid row per activity × funding source × unit; one cell per month.
  const groups = new Map<string, { label: string; category: string; funding: string | null; unit: string; byMonth: Map<string, (typeof lines)[number]> }>();
  for (const l of lines) {
    const key = `${l.activity_en.toLowerCase()}|${l.funding_source ?? ''}|${l.target_unit}`;
    const g = groups.get(key) ?? { label: activity(l), category: l.category, funding: l.funding_source, unit: l.target_unit, byMonth: new Map() };
    g.byMonth.set(l.period_month, l);
    groups.set(key, g);
  }
  const quarterName = `${monthLabel(locale, months[0])} – ${monthLabel(locale, months[2])}`;
  const back = `${base}?q=${quarter}`;
  return (
    <section className="grid gap-4" aria-label={t('record.tabs.plan')}>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-semibold">{t('plan.title', { quarter: quarterName })}</h2>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('plan.intro')}</p>
        </div>
        <div className="flex flex-wrap gap-2">
          <nav aria-label={t('plan.quarterNav')} className="flex gap-2">
            <Link className="btn btn-ghost btn-sm" href={`${base}?q=${shiftQuarter(quarter, -1)}`}>{t('plan.previous')}</Link>
            <Link className="btn btn-ghost btn-sm" href={`${base}?q=${shiftQuarter(quarter, 1)}`}>{t('plan.next')}</Link>
          </nav>
          {canUpdate ? <Link href={`${base}/new?month=${months[0].slice(0, 7)}`} className="btn btn-primary"><Icon name="plus" />{t('plan.add')}</Link> : null}
        </div>
      </div>
      {lines.length === 0 ? <EmptyState title={t('plan.empty')}><p>{t('plan.emptyHint')}</p></EmptyState> : (
        <>
          <ScrollRegion label={t('plan.gridCaption')}>
            <table className="data-table" data-testid="plan-grid">
              <caption className="sr-only">{t('plan.gridCaption')}</caption>
              <thead>
                <tr>
                  <th scope="col">{t('plan.fields.activity')}</th>
                  <th scope="col">{t('plan.fields.funding')}</th>
                  {months.map((m) => <th key={m} scope="col">{monthLabel(locale, m)}</th>)}
                  <th scope="col">{t('plan.quarterCol')}</th>
                </tr>
              </thead>
              <tbody>
                {[...groups.values()].map((g) => {
                  const cells = months.map((m) => g.byMonth.get(m) ?? null);
                  const target = cells.reduce((n, c) => n + (c?.target_value ?? 0), 0);
                  const done = cells.reduce((n, c) => n + (c?.achieved ?? 0), 0);
                  return (
                    <tr key={`${g.label}-${g.funding}-${g.unit}`}>
                      <th scope="row" className="text-left font-medium normal-case tracking-normal text-fg">
                        {g.label}<span className="block text-xs font-normal text-muted">{t(`vocab.category.${g.category}`)}</span>
                      </th>
                      <td>{g.funding ?? '—'}</td>
                      {cells.map((c, i) => (
                        <td key={months[i]} className="tabular whitespace-nowrap">
                          {c ? t('plan.cell', { done: num(locale, c.achieved), target: num(locale, c.target_value) }) : '—'}
                        </td>
                      ))}
                      <td className="tabular whitespace-nowrap">
                        {t('plan.cellUnit', { done: num(locale, done), target: num(locale, target), unit: t(`vocab.unit.${g.unit}`) })}
                        <span className="block text-xs text-muted">{target > 0 ? percent(locale, Math.min(done / target, 1)) : '—'}</span>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </ScrollRegion>
          <ScrollRegion label={t('plan.linesTitle')}>
            <table className="data-table" data-testid="plan-lines">
              <caption className="border-b border-border-subtle px-4 py-3 text-left font-semibold">{t('plan.linesTitle')}</caption>
              <thead>
                <tr>
                  <th scope="col">{t('plan.fields.month')}</th>
                  <th scope="col">{t('plan.fields.activity')}</th>
                  <th scope="col">{t('plan.fields.target')}</th>
                  <th scope="col">{t('plan.achieved')}</th>
                  <th scope="col">{t('plan.achievedVerified')}</th>
                  <th scope="col">{tc('shared.trustLabel')}</th>
                  <th scope="col">{tc('shared.actions')}</th>
                </tr>
              </thead>
              <tbody>
                {lines.map((l) => {
                  const title = `${activity(l)} · ${monthLabel(locale, l.period_month)}`;
                  const unit = t(`vocab.unit.${l.target_unit}`);
                  return (
                    <tr key={l.id}>
                      <td className="whitespace-nowrap">{monthLabel(locale, l.period_month)}</td>
                      <td>{activity(l)}<span className="block text-xs text-muted">{l.funding_source ?? ''}</span></td>
                      <td className="tabular">{num(locale, l.target_value)} {unit}</td>
                      <td className="tabular">{num(locale, l.achieved)}</td>
                      <td className="tabular">{num(locale, l.achieved_verified)}</td>
                      <td><TrustChip level={l.trust_level} label={tc(`shared.trust.${l.trust_level}`)} /></td>
                      <td>
                        <RowActions s={s} district={district} type="plan_line" removeType={l.entries === 0 ? 'plan_line' : undefined} id={l.id} title={title}
                          editHref={`${base}/${l.id}`} back={back} row={l}
                          extra={canUpdate ? <Link className="btn btn-ghost btn-sm" href={`/d/${district}/ifc/clusters/${id}/achievements/new?line=${l.id}`}
                            aria-label={t('plan.recordLabel', { title })}>{t('plan.record')}</Link> : undefined} />
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </ScrollRegion>
          <p className="text-xs text-muted">{t('plan.note')}</p>
        </>
      )}
    </section>
  );
}

async function Achievements({ s, district, id }: TabProps) {
  const [t, tc, locale, rows] = await Promise.all([getTranslations('ifc'), getTranslations('chc'), getLocale(), listAchievements(s.be, district, id)]);
  const base = `/d/${district}/ifc/clusters/${id}/achievements`;
  const canUpdate = s.permissions.has(IFC_PERMISSIONS.update);
  return (
    <section className="grid gap-4" aria-label={t('record.tabs.achievements')}>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-semibold">{t('record.tabs.achievements')}</h2>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('achievements.intro')}</p>
        </div>
        {canUpdate ? <Link href={`${base}/new`} className="btn btn-primary"><Icon name="plus" />{t('achievements.add')}</Link> : null}
      </div>
      <Collection id="ifc-achievements" testId="achievement" label={t('record.tabs.achievements')} flat defaultView="table" pageSize={20}
        groups={[{ id: 'all', title: t('record.tabs.achievements') }]}
        items={rows.map((r) => {
          const activity = placeName(locale, r.activity_en, r.activity_te);
          const title = `${activity} · ${formatDay(locale, r.achieved_on)}`;
          const value = `${num(locale, r.value)} ${r.target_unit ? t(`vocab.unit.${r.target_unit}`) : ''}`.trim();
          const actions = { s, district, type: 'achievement' as const, removeType: 'achievement' as const, id: r.id, title, editHref: `${base}/${r.id}`, back: base, row: r };
          return {
            id: r.id,
            group: 'all',
            search: [activity, r.source_note ?? '', r.notes ?? ''].join(' '),
            facets: { activity, trust: r.trust_level },
            sort: { date: r.achieved_on, activity, value: r.value },
            card: (
              <ColCard testId="achievement-card" title={activity} titleNote={formatDay(locale, r.achieved_on)}
                chips={<TrustChip level={r.trust_level} label={tc(`shared.trust.${r.trust_level}`)} />}
                value={value} valueNote={r.period_month ? monthLabel(locale, r.period_month) : null}
                meta={<><span>{r.source_note}</span>{r.notes ? <span>{r.notes}</span> : null}</>}
                actions={<RowActions {...actions} inCard />} />
            ),
            row: (
              <tr>
                <td className="tabular whitespace-nowrap">{formatDay(locale, r.achieved_on)}</td>
                <td>{activity}{r.period_month ? <span className="block text-xs text-muted">{monthLabel(locale, r.period_month)}</span> : null}</td>
                <td className="tabular">{value}</td>
                <td>{r.source_note}{r.notes ? <span className="block text-xs text-muted">{r.notes}</span> : null}</td>
                <td>
                  <TrustChip level={r.trust_level} label={tc(`shared.trust.${r.trust_level}`)} />
                  {r.verified_by_name && r.trust_level === 'verified' ? <span className="block text-xs text-muted">{r.verified_by_name}</span> : null}
                </td>
                <td><RowActions {...actions} /></td>
              </tr>
            ),
          };
        })}
        columns={[
          { label: t('achievements.fields.date') }, { label: t('achievements.fields.line') }, { label: t('achievements.fields.value') },
          { label: t('achievements.fields.source') }, { label: tc('shared.trustLabel') }, { label: tc('shared.actions') },
        ]}
        sorts={[
          { id: 'date', label: tc('entries.sort.newest'), key: 'date', dir: 'desc' },
          { id: 'activity', label: tc('entries.sort.name'), key: 'activity', dir: 'asc' },
          { id: 'value', label: tc('entries.sort.largest'), key: 'value', dir: 'desc' },
        ]}
        facets={[
          { id: 'activity', label: t('achievements.fields.line'), options: [...new Set(rows.map((r) => placeName(locale, r.activity_en, r.activity_te)))].map((v) => ({ value: v, label: v })) },
          { id: 'trust', label: tc('shared.trustLabel'), options: (['reported', 'verified'] as const).map((v) => ({ value: v, label: tc(`shared.trust.${v}`) })) },
        ]}
        empty={<EmptyState title={t('achievements.empty')}><p>{t('achievements.emptyHint')}</p></EmptyState>} />
    </section>
  );
}

async function Lsc({ s, district, id }: TabProps) {
  const [t, tc, locale, lsc, log] = await Promise.all([
    getTranslations('ifc'), getTranslations('chc'), getLocale(), clusterLsc(s.be, district, id), listLscServices(s.be, district, id),
  ]);
  const base = `/d/${district}/ifc/clusters/${id}/lsc`;
  const canUpdate = s.permissions.has(IFC_PERMISSIONS.update);
  if (!lsc) {
    return (
      <section className="grid gap-4" aria-label={t('record.tabs.lsc')}>
        <EmptyState title={t('lsc.none')}><p>{t('lsc.noneHint')}</p></EmptyState>
        {canUpdate ? <Link href={`${base}/setup`} className="btn btn-primary w-fit"><Icon name="plus" />{t('lsc.setup')}</Link> : null}
      </section>
    );
  }
  const name = placeName(locale, lsc.name_en, lsc.name_te);
  return (
    <section className="grid gap-5" aria-label={t('record.tabs.lsc')}>
      <section className="card grid gap-4 p-4" aria-labelledby="lsc-title">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div className="flex flex-wrap items-center gap-3">
            <h2 id="lsc-title" className="text-xl font-semibold">{name}</h2>
            <span className="pill" data-tone={lsc.status === 'operational' ? 'ok' : lsc.status === 'premises_identified' ? 'warn' : 'bad'} data-testid="lsc-status">
              {t(`vocab.lscStatus.${lsc.status}`)}
            </span>
            <TrustChip level={lsc.trust_level} label={tc(`shared.trust.${lsc.trust_level}`)} />
          </div>
          <div className="row-actions">
            {canUpdate ? <Link href={`${base}/setup`} className="btn btn-ghost btn-sm">{t('lsc.edit')}</Link> : null}
            {canVerifyRow(s.permissions, IFC_PERMISSIONS.verify, lsc)
              ? <VerifyButton module="ifc" district={district} itemType="lsc" id={lsc.id} back={base} title={name} /> : null}
          </div>
        </div>
        <dl className="dl-grid">
          <div><dt>{t('lsc.fields.services')}</dt><dd>{lsc.services.length ? lsc.services.map((v) => t(`vocab.service.${v}`)).join(', ') : '—'}</dd></div>
          <div><dt>{t('lsc.fields.location')}</dt><dd>{lsc.location_name_en ? placeName(locale, lsc.location_name_en, lsc.location_name_te) : '—'}{lsc.location_note ? <span className="block text-xs text-muted">{lsc.location_note}</span> : null}</dd></div>
          <div><dt>{t('lsc.fields.openedOn')}</dt><dd>{lsc.opened_on ? formatDay(locale, lsc.opened_on) : '—'}</dd></div>
          <div><dt>{t('lsc.log.households')}</dt><dd className="tabular">{num(locale, lsc.households_served)}</dd></div>
        </dl>
      </section>
      <section className="grid gap-4" aria-labelledby="log-title">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 id="log-title" className="text-xl font-semibold">{t('lsc.log.title')}</h2>
            <p className="mt-1 max-w-prose text-sm text-muted">{t('lsc.log.intro')}</p>
          </div>
          {canUpdate ? <Link href={`${base}/new`} className="btn btn-primary"><Icon name="plus" />{t('lsc.log.add')}</Link> : null}
        </div>
        <Collection id="ifc-lsc-log" testId="lsc-log" label={t('lsc.log.title')} flat defaultView="table" pageSize={20}
          groups={[{ id: 'all', title: t('lsc.log.title') }]}
          items={log.map((r) => {
            const service = t.has(`vocab.service.${r.service}`) ? t(`vocab.service.${r.service}`) : r.service;
            const title = `${service} · ${formatDay(locale, r.served_on)}`;
            const actions = { s, district, type: 'lsc_service' as const, removeType: 'lsc_service' as const, id: r.id, title, editHref: `${base}/${r.id}`, back: base, row: r };
            return {
              id: r.id,
              group: 'all',
              search: [service, r.description ?? ''].join(' '),
              facets: { service: r.service, trust: r.trust_level },
              sort: { date: r.served_on, households: r.households_served, value: r.value_inr },
              card: (
                <ColCard testId="lsc-card" title={service} titleNote={formatDay(locale, r.served_on)}
                  chips={<TrustChip level={r.trust_level} label={tc(`shared.trust.${r.trust_level}`)} />}
                  value={num(locale, r.households_served)} valueNote={t('lsc.log.households')}
                  meta={<><span>{t('lsc.log.value')}: {rupees(locale, r.value_inr)}</span>{r.description ? <span>{r.description}</span> : null}</>}
                  actions={<RowActions {...actions} inCard />} />
              ),
              row: (
                <tr>
                  <td className="tabular whitespace-nowrap">{formatDay(locale, r.served_on)}</td>
                  <td>{service}</td>
                  <td className="tabular">{num(locale, r.households_served)}</td>
                  <td className="tabular">{rupees(locale, r.value_inr)}</td>
                  <td>{r.description ?? '—'}</td>
                  <td><TrustChip level={r.trust_level} label={tc(`shared.trust.${r.trust_level}`)} /></td>
                  <td><RowActions {...actions} /></td>
                </tr>
              ),
            };
          })}
          columns={[
            { label: t('lsc.log.date') }, { label: t('lsc.log.service') }, { label: t('lsc.log.households') }, { label: t('lsc.log.value') },
            { label: t('lsc.log.description') }, { label: tc('shared.trustLabel') }, { label: tc('shared.actions') },
          ]}
          sorts={[
            { id: 'date', label: tc('entries.sort.newest'), key: 'date', dir: 'desc' },
            { id: 'households', label: tc('entries.sort.mostHouseholds'), key: 'households', dir: 'desc' },
          ]}
          facets={[
            { id: 'service', label: t('lsc.log.service'), options: [...new Set(log.map((r) => r.service))].map((v) => ({ value: v, label: t.has(`vocab.service.${v}`) ? t(`vocab.service.${v}`) : v })) },
            { id: 'trust', label: tc('shared.trustLabel'), options: (['reported', 'verified'] as const).map((v) => ({ value: v, label: tc(`shared.trust.${v}`) })) },
          ]}
          empty={<EmptyState title={t('lsc.log.empty')} />} />
      </section>
    </section>
  );
}

async function History({ s, district, id }: TabProps) {
  const [tc, rows] = await Promise.all([getTranslations('chc'), clusterHistory(s.be, district, id)]);
  return <AgriHistory rows={rows} typeLabel={(type) => (tc.has(`shared.itemType.${type}`) ? tc(`shared.itemType.${type}`) : type)} />;
}
