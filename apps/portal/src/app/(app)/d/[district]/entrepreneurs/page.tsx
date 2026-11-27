import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Notice } from '@/components/notice';
import { Kpi } from '@/components/agri/kpi';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColStats } from '@/components/collection/parts';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { ProjNotices, StatusChip } from '@/components/projects/proj-view';
import { num, rupees } from '@/lib/agri-view';
import { canonicalTone, labelOf, matchesText, PROJ_PERMISSIONS, share } from '@/lib/projects-view';
import { canonicalLabel } from '@/server/projects-options';
import { listUnits, pipeline, projTypes, projVocab, requireEntrepreneurs, type ProjSession } from '@/server/projects';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('entrepreneurs'))('title') };
}

type Filters = { type?: string; mandal?: string; stage?: string; sector?: string; q?: string; done?: string; error?: string };

/**
 * Pipeline by stage: units that REACHED each stage (cumulative, as SERP counts) and units AT each stage now, the farm /
 * non-farm and new / existing splits, by mandal and sector, and the list of entrepreneurs (codes, never names). Counts come
 * from the units recorded here; RLS limits an APM or CRP to their own area.
 */
// helpKey: entrepreneurs.pipeline
export default async function EntrepreneursPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<Filters> }) {
  const { district } = await params;
  const s = await requireEntrepreneurs(district);
  return <Suspense fallback={<LoadingBlock />}><Pipeline s={s} district={district} f={await searchParams} /></Suspense>;
}

async function Pipeline({ s, district, f }: { s: ProjSession; district: string; f: Filters }) {
  const [t, tp, tc, locale, types, vocab] = await Promise.all([
    getTranslations('entrepreneurs'), getTranslations('projects'), getTranslations('collection'), getLocale(), projTypes(s.be, district), projVocab(s.be),
  ]);
  const root = `/d/${district}/entrepreneurs`;
  const pipelines = types.filter((x) => x.enterprise_pipeline);
  const type = pipelines.find((x) => x.code === f.type) ?? pipelines[0] ?? null;
  const head = (
    <div className="flex flex-wrap items-center justify-between gap-3">
      <div>
        <h1 className="text-2xl font-semibold">{t('title')}</h1>
        <p className="mt-1 max-w-prose text-sm text-muted">{t('intro')}</p>
      </div>
    </div>
  );
  if (!type) return <div className="grid gap-5">{head}<EmptyState title={t('noTemplate')}><p>{t('noTemplateHint')}</p></EmptyState></div>;
  const [pipe, all] = await Promise.all([pipeline(s.be, district, type.code, f.mandal || null), listUnits(s.be, district, null, null, type.code)]);
  if (!pipe) return <div className="grid gap-5">{head}<EmptyState title={t('noTemplate')} /></div>;
  const canAdd = s.permissions.has(PROJ_PERMISSIONS.unitCreate) && pipe.projects.length > 0;
  const mandals = [...new Map(all.filter((u) => u.mandal_id).map((u) => [u.mandal_id!, labelOf(locale, u.mandal_name_en, u.mandal_name_te)])).entries()]
    .sort((a, b) => a[1].localeCompare(b[1]));
  const sectorName = (code: string | null) => {
    const sec = pipe.type.sectors.find((x) => x.code === code);
    return sec ? labelOf(locale, sec.name_en, sec.name_te) : (code ?? '—');
  };
  const shown = all.filter((u) => (!f.mandal || u.mandal_id === f.mandal) && (!f.stage || u.stage_code === f.stage)
    && (!f.sector || u.sector_code === f.sector) && matchesText(f.q ?? '', u.code, u.shg_name_en, u.shg_name_te, u.activity_en, u.activity_te));
  const filtered = Boolean(f.mandal || f.stage || f.sector || f.q);
  const first = pipe.stages.find((x) => !x.exception)?.reached ?? 0;
  const canEdit = s.permissions.has(PROJ_PERMISSIONS.unitUpdate);
  const stageLabel = (code: string) => {
    const st = pipe.stages.find((x) => x.code === code);
    return st ? labelOf(locale, st.name_en, st.name_te) : code;
  };
  const stageOrder = [...pipe.stages.map((x) => x.code), ...shown.map((u) => u.stage_code)];
  const groups = [...new Set(stageOrder)].filter((code) => shown.some((u) => u.stage_code === code)).map((code) => ({
    id: code, title: stageLabel(code), subtitle: t('caption', { n: shown.filter((u) => u.stage_code === code).length }),
  }));
  const items: CollectionItem[] = shown.map((u) => {
    const shg = u.shg_name_en ? labelOf(locale, u.shg_name_en, u.shg_name_te) : '—';
    const place = labelOf(locale, u.place_name_en, u.place_name_te);
    const sector = labelOf(locale, u.sector_name_en, u.sector_name_te) || '—';
    const stage = labelOf(locale, u.stage_name_en, u.stage_name_te) || u.stage_code;
    return {
      id: u.id,
      group: u.stage_code,
      sort: { code: u.code, credit: u.credit_amount, recent: u.last_event_at ?? u.updated_at },
      card: (
        <ColCard testId="entrepreneur-card" data={{ stage: u.stage_code }} title={u.code} href={`${root}/${u.id}`}
          titleNote={u.activity_en ? labelOf(locale, u.activity_en, u.activity_te) : null} tone={canonicalTone(u.canonical_status) ?? 'info'}
          chips={<StatusChip code={u.canonical_status} label={stage} />}
          meta={<>
            <span>{tp('fields.shg')}: {shg}</span>
            <span>{place}{u.place_level === 'village' ? ` · ${labelOf(locale, u.mandal_name_en, u.mandal_name_te)}` : ''}</span>
            <span>{tp('fields.sector')}: {sector}</span>
          </>}
          value={rupees(locale, u.credit_amount)} valueNote={tp('fields.creditAmount')}
          footer={<>
            <span className="sr-only">{canonicalLabel(vocab, u.canonical_status, locale)}</span>
            {u.pending_events > 0 ? <span>{tp('unit.pending', { n: u.pending_events })}</span> : null}
          </>}
          actions={<>
            <ColAction href={`${root}/${u.id}`} label={t('cards.openOf', { code: u.code })}>{t('cards.open')}</ColAction>
            {canEdit ? <ColAction href={`${root}/${u.id}/edit`} testId="entrepreneur-edit" label={t('cards.editOf', { code: u.code })}>{t('cards.edit')}</ColAction> : null}
          </>} />
      ),
      row: (
        <tr>
          <td>
            <Link href={`${root}/${u.id}`} className="link font-medium tabular">{u.code}</Link>
            {u.activity_en ? <span className="block text-xs text-muted">{labelOf(locale, u.activity_en, u.activity_te)}</span> : null}
          </td>
          <td>{shg}</td>
          <td>{place}{u.place_level === 'village' ? <span className="block text-xs text-muted">{labelOf(locale, u.mandal_name_en, u.mandal_name_te)}</span> : null}</td>
          <td>{sector}</td>
          <td>
            <StatusChip code={u.canonical_status} label={stage} />
            <span className="sr-only"> ({canonicalLabel(vocab, u.canonical_status, locale)})</span>
            {u.pending_events > 0 ? <span className="block text-xs text-muted">{tp('unit.pending', { n: u.pending_events })}</span> : null}
          </td>
          <td className="tabular">{rupees(locale, u.credit_amount)}</td>
          {canEdit ? <td><ColAction href={`${root}/${u.id}/edit`} label={t('cards.editOf', { code: u.code })}>{t('cards.edit')}</ColAction></td> : null}
        </tr>
      ),
    };
  });
  const columns = [
    { label: tp('fields.code') }, { label: tp('fields.shg') }, { label: tp('fields.place') }, { label: tp('fields.sector') },
    { label: tp('fields.stage') }, { label: tp('fields.creditAmount') }, ...(canEdit ? [{ label: tp('cards.actions') }] : []),
  ];
  const keep = (extra: Record<string, string>) => {
    const qs = new URLSearchParams({ ...(pipelines.length > 1 ? { type: type.code } : {}), ...extra });
    return `${root}${qs.toString() ? `?${qs}` : ''}`;
  };
  return (
    <div className="grid gap-5">
      <ProjNotices done={f.done} error={f.error} />
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('intro')}</p>
        </div>
        {canAdd ? <Link href={`${root}/new${pipelines.length > 1 ? `?type=${type.code}` : ''}`} className="btn btn-primary"><Icon name="plus" />{t('add')}</Link> : null}
      </div>
      {pipelines.length > 1 ? (
        <nav aria-label={t('typesLabel')} className="subnav">
          {pipelines.map((x) => <Link key={x.code} href={`${root}?type=${x.code}`} aria-current={x.code === type.code ? 'page' : undefined}>{labelOf(locale, x.name_en, x.name_te)}</Link>)}
        </nav>
      ) : null}
      {pipe.projects.length === 0 ? (
        <EmptyState title={t('noProject')}>
          <p>{t('noProjectHint')}</p>
          {s.permissions.has(PROJ_PERMISSIONS.create)
            ? <p><Link className="link" href={`/d/${district}/projects/new?type=${pipe.type.id}`}>{t('createProject')}</Link></p> : null}
        </EmptyState>
      ) : null}
      <section className="card grid gap-3 p-4" aria-labelledby="funnel-title">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <h2 id="funnel-title" className="font-semibold">{t('funnel')}</h2>
          {f.mandal ? <span className="pill">{mandals.find(([id]) => id === f.mandal)?.[1] ?? ''}</span> : null}
        </div>
        <ol className="proj-funnel" data-testid="pipeline-funnel">
          {pipe.stages.filter((x) => !x.exception).map((x) => (
            <li key={x.code} className="proj-funnel-stage" data-stage={x.code}>
              <span className="text-sm font-semibold">{labelOf(locale, x.name_en, x.name_te)}</span>
              <span className="proj-funnel-n tabular" data-testid={`reached-${x.code}`}>{num(locale, x.reached ?? 0)}</span>
              <span className="text-xs text-muted">{t('reached')}{share(x.reached ?? 0, first) !== null && x.code !== pipe.stages[0]?.code ? ` · ${share(x.reached ?? 0, first)}%` : ''}</span>
              <span className="text-xs">
                <Link className="link" href={keep({ ...(f.mandal ? { mandal: f.mandal } : {}), stage: x.code })}>{t('atNow', { n: num(locale, x.at) })}</Link>
              </span>
              {x.description_en ? <span className="text-xs text-muted">{x.description_en}</span> : null}
            </li>
          ))}
        </ol>
        {pipe.stages.some((x) => x.exception && x.at > 0) ? (
          <p className="text-sm" data-testid="pipeline-exceptions">
            {pipe.stages.filter((x) => x.exception && x.at > 0).map((x) => `${labelOf(locale, x.name_en, x.name_te)}: ${num(locale, x.at)}`).join(' · ')}
          </p>
        ) : null}
        <Notice tone="info">{t('countsNote')}</Notice>
      </section>
      <div className="agri-kpi-grid" data-testid="pipeline-kpis">
        <Kpi testId="kpi-entrepreneurs" label={t('kpi.total')} value={num(locale, pipe.totals.units)} sub={t('kpi.grounded', { n: num(locale, pipe.totals.achieved) })} />
        <Kpi testId="kpi-farm" label={t('kpi.farm')} value={num(locale, pipe.totals.farm)} sub={t('kpi.grounded', { n: num(locale, pipe.totals.farm_achieved) })} />
        <Kpi testId="kpi-nonfarm" label={t('kpi.nonFarm')} value={num(locale, pipe.totals.non_farm)} sub={t('kpi.grounded', { n: num(locale, pipe.totals.non_farm_achieved) })} />
        <Kpi testId="kpi-new" label={t('kpi.newExisting')} value={`${num(locale, pipe.totals.new)} / ${num(locale, pipe.totals.existing)}`} sub={t('kpi.dropped', { n: num(locale, pipe.cancelled) })} />
      </div>
      <div className="grid gap-5 lg:grid-cols-2">
        <section className="card" aria-labelledby="mandal-title">
          <h2 id="mandal-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('byMandal')}</h2>
          {pipe.by_mandal.length === 0 ? <p className="p-4 text-sm text-muted">{t('none')}</p> : (
            <ScrollRegion label={t('byMandal')} card={false}>
              <table className="data-table" data-testid="pipeline-mandals">
                <thead><tr><th scope="col">{tp('fields.mandal')}</th><th scope="col">{t('kpi.total')}</th><th scope="col">{t('groundedCol')}</th></tr></thead>
                <tbody>
                  {pipe.by_mandal.map((m) => (
                    <tr key={m.mandal_id}>
                      <th scope="row" className="text-left font-medium normal-case tracking-normal text-fg">
                        <Link className="link" href={keep({ mandal: m.mandal_id })}>{labelOf(locale, m.name_en, m.name_te)}</Link>
                      </th>
                      <td className="tabular">{num(locale, m.n)}</td>
                      <td className="tabular">{num(locale, m.achieved)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </ScrollRegion>
          )}
        </section>
        <section className="card" aria-labelledby="sector-title">
          <h2 id="sector-title" className="border-b border-border-subtle px-4 py-3 font-semibold">{t('bySector')}</h2>
          {pipe.by_sector.length === 0 ? <p className="p-4 text-sm text-muted">{t('none')}</p> : (
            <ScrollRegion label={t('bySector')} card={false}>
              <table className="data-table" data-testid="pipeline-sectors">
                <thead><tr><th scope="col">{tp('fields.sector')}</th><th scope="col">{t('kpi.total')}</th><th scope="col">{t('groundedCol')}</th></tr></thead>
                <tbody>
                  {pipe.by_sector.map((x) => (
                    <tr key={x.code ?? 'none'}><td>{sectorName(x.code)}</td><td className="tabular">{num(locale, x.n)}</td><td className="tabular">{num(locale, x.achieved)}</td></tr>
                  ))}
                </tbody>
              </table>
            </ScrollRegion>
          )}
        </section>
      </div>
      <section className="grid gap-3" aria-labelledby="list-title">
        <h2 id="list-title" className="text-lg font-semibold">{t('list')}</h2>
        {all.length > 0 ? (
          <form method="get" className="card filters p-4" role="search" aria-label={tp('filters.label')}>
            {pipelines.length > 1 ? <input type="hidden" name="type" value={type.code} /> : null}
            <div className="grid gap-1.5">
              <label htmlFor="flt-q" className="text-sm font-medium">{t('search')}</label>
              <input id="flt-q" name="q" className="input" defaultValue={f.q ?? ''} />
            </div>
            <div className="grid gap-1.5">
              <label htmlFor="flt-mandal" className="text-sm font-medium">{tp('fields.mandal')}</label>
              <select id="flt-mandal" name="mandal" className="input" defaultValue={f.mandal ?? ''}>
                <option value="">{tp('filters.all')}</option>
                {mandals.map(([id, name]) => <option key={id} value={id}>{name}</option>)}
              </select>
            </div>
            <div className="grid gap-1.5">
              <label htmlFor="flt-stage" className="text-sm font-medium">{tp('fields.stage')}</label>
              <select id="flt-stage" name="stage" className="input" defaultValue={f.stage ?? ''}>
                <option value="">{tp('filters.all')}</option>
                {pipe.stages.map((x) => <option key={x.code} value={x.code}>{labelOf(locale, x.name_en, x.name_te)}</option>)}
              </select>
            </div>
            <div className="grid gap-1.5">
              <label htmlFor="flt-sector" className="text-sm font-medium">{tp('fields.sector')}</label>
              <select id="flt-sector" name="sector" className="input" defaultValue={f.sector ?? ''}>
                <option value="">{tp('filters.all')}</option>
                {pipe.type.sectors.map((x) => <option key={x.code} value={x.code}>{labelOf(locale, x.name_en, x.name_te)}</option>)}
              </select>
            </div>
            <div className="flex flex-wrap gap-2">
              <button type="submit" className="btn btn-primary">{tp('filters.apply')}</button>
              {filtered ? <Link href={keep({})} className="btn btn-ghost">{tp('filters.clear')}</Link> : null}
            </div>
          </form>
        ) : null}
        {all.length === 0 ? <EmptyState title={t('empty')}><p>{t('emptyHint')}</p></EmptyState>
          : shown.length === 0 ? <EmptyState title={tp('filters.none')}><p>{tp('filters.noneHint')}</p></EmptyState> : (
            <div data-testid="entrepreneur-table">
              <Collection id="entrepreneurs" testId="entrepreneurs" label={t('list')} level={3} search={false} pageSize={8} open="all"
                groups={groups} items={items} columns={columns}
                sorts={[
                  { id: 'code', label: t('cards.sortCode'), key: 'code', dir: 'asc' },
                  { id: 'credit', label: tc('sortLargest'), key: 'credit', dir: 'desc' },
                  { id: 'recent', label: tc('sortNewest'), key: 'recent', dir: 'desc' },
                ]}
                stats={<ColStats items={[{ label: t('kpi.total'), value: num(locale, shown.length) }]} />} />
            </div>
          )}
      </section>
      {pipe.type.sources_en ? <p className="text-xs text-muted">{tp('record.sources')} {pipe.type.sources_en}</p> : null}
    </div>
  );
}
