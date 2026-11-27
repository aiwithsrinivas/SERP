import type { Metadata } from 'next';
import Link from 'next/link';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { stageName } from '@serp/db/projects';
import { EmptyState } from '@/components/empty-state';
import { Icon } from '@/components/icon';
import { LoadingBlock } from '@/components/loading-block';
import { Kpi } from '@/components/agri/kpi';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard, ColStats } from '@/components/collection/parts';
import { ProjNotices, StatusChip } from '@/components/projects/proj-view';
import { num } from '@/lib/agri-view';
import { formatDay } from '@/lib/names';
import { canonicalTone, labelOf, matchesText, PROJ_PERMISSIONS } from '@/lib/projects-view';
import { canonicalLabel } from '@/server/projects-options';
import { listProjects, projVocab, requireProjects, type ProjSession } from '@/server/projects';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('projects'))('title') };
}

type Filters = { q?: string; programme?: string; status?: string; mandal?: string; type?: string; done?: string; error?: string };

/**
 * Projects of the district with filters (programme, canonical status, mandal, template), shown as cards grouped by status
 * (collection pattern: collapsible groups, "Show all", sort, cards / table). RLS: an APM sees district-wide projects and
 * those of their mandal. Edit on a card for holders of proj.project.update (the record page checks again; RLS decides).
 */
// helpKey: projects.register
export default async function ProjectsPage({ params, searchParams }: { params: Promise<{ district: string }>; searchParams: Promise<Filters> }) {
  const { district } = await params;
  const s = await requireProjects(district);
  return <Suspense fallback={<LoadingBlock />}><Projects s={s} district={district} f={await searchParams} /></Suspense>;
}

async function Projects({ s, district, f }: { s: ProjSession; district: string; f: Filters }) {
  const [t, tc, locale, rows, vocab] = await Promise.all([
    getTranslations('projects'), getTranslations('collection'), getLocale(), listProjects(s.be, district), projVocab(s.be),
  ]);
  const root = `/d/${district}/projects`;
  const o = s.overview;
  const uniq = (pairs: [string, string][]) => [...new Map(pairs).entries()].sort((a, b) => a[1].localeCompare(b[1]));
  const programmes = uniq(rows.filter((r) => r.programme_id).map((r) => [r.programme_id!, labelOf(locale, r.programme_name_en, r.programme_name_te)]));
  const mandals = uniq(rows.filter((r) => r.mandal_id).map((r) => [r.mandal_id!, labelOf(locale, r.mandal_name_en, r.mandal_name_te)]));
  const types = uniq(rows.map((r) => [r.type_code, labelOf(locale, r.type_name_en, r.type_name_te)]));
  const shown = rows.filter((r) => matchesText(f.q ?? '', r.name_en, r.name_te, r.code)
    && (!f.programme || r.programme_id === f.programme) && (!f.status || r.canonical_status === f.status)
    && (!f.mandal || (f.mandal === 'district' ? !r.mandal_id : r.mandal_id === f.mandal)) && (!f.type || r.type_code === f.type));
  const filtered = Boolean(f.q || f.programme || f.status || f.mandal || f.type);
  const canEdit = s.permissions.has(PROJ_PERMISSIONS.update);
  const statuses = [...vocab.canonical.map((c) => c.code), ...new Set(shown.map((r) => r.canonical_status))];
  const groups = [...new Set(statuses)].filter((code) => shown.some((r) => r.canonical_status === code)).map((code) => ({
    id: code, title: canonicalLabel(vocab, code, locale), subtitle: t('list.caption', { n: shown.filter((r) => r.canonical_status === code).length }),
  }));
  const items: CollectionItem[] = shown.map((r) => {
    const name = labelOf(locale, r.name_en, r.name_te);
    const pct = r.units_total > 0 ? Math.round((r.units_achieved / r.units_total) * 1000) / 10 : null;
    const unitsText = t('list.unitsOf', { achieved: num(locale, r.units_achieved), total: num(locale, r.units_total) });
    const next = r.next_milestone_name_en ? labelOf(locale, r.next_milestone_name_en, r.next_milestone_name_te) : null;
    return {
      id: r.id,
      group: r.canonical_status,
      sort: { name, progress: pct, next: r.next_milestone_on, late: r.milestones_late },
      card: (
        <ColCard testId="project-card" data={{ status: r.canonical_status }} title={name} href={`${root}/${r.id}`}
          titleNote={`${r.code} · ${labelOf(locale, r.type_name_en, r.type_name_te)}`} tone={canonicalTone(r.canonical_status) ?? 'info'}
          chips={<StatusChip code={r.canonical_status} label={stageName(r.template, 'project', r.stage_code, locale)} />}
          meta={<>
            <span>{r.programme_id ? labelOf(locale, r.programme_name_en, r.programme_name_te) : t('cards.noProgramme')}</span>
            <span>{r.mandal_id ? labelOf(locale, r.mandal_name_en, r.mandal_name_te) : t('fields.districtWide')}</span>
          </>}
          value={unitsText}
          progress={r.units_total > 0 ? { pct, label: pct === null ? '—' : `${num(locale, pct)}%`, tone: 'info' } : null}
          footer={<>
            <span>{t('list.next')}: {next ?? '—'}{r.next_milestone_on ? ` · ${formatDay(locale, r.next_milestone_on)}` : ''}</span>
            {r.milestones_late > 0 ? <span className="pill" data-tone="bad">{t('list.late', { n: r.milestones_late })}</span> : null}
            {r.pending_events > 0 ? <span>{t('cards.pending', { n: num(locale, r.pending_events) })}</span> : null}
          </>}
          actions={<>
            <ColAction href={`${root}/${r.id}`} label={t('cards.openOf', { name })}>{t('cards.open')}</ColAction>
            {canEdit ? <ColAction href={`${root}/${r.id}/edit`} testId="project-edit" label={t('cards.editOf', { name })}>{t('cards.edit')}</ColAction> : null}
          </>} />
      ),
      row: (
        <tr>
          <td>
            <Link href={`${root}/${r.id}`} className="link font-medium">{name}</Link>
            <span className="block text-xs text-muted">{r.code} · {labelOf(locale, r.type_name_en, r.type_name_te)}</span>
          </td>
          <td>{r.programme_id ? labelOf(locale, r.programme_name_en, r.programme_name_te) : '—'}</td>
          <td>{r.mandal_id ? labelOf(locale, r.mandal_name_en, r.mandal_name_te) : t('fields.districtWide')}</td>
          <td>
            <StatusChip code={r.canonical_status} label={canonicalLabel(vocab, r.canonical_status, locale)} />
            <span className="block text-xs text-muted">{stageName(r.template, 'project', r.stage_code, locale)}</span>
          </td>
          <td className="tabular">{unitsText}</td>
          <td>
            {next ?? '—'}
            {r.next_milestone_on ? <span className="block text-xs text-muted">{formatDay(locale, r.next_milestone_on)}</span> : null}
            {r.milestones_late > 0 ? <span className="pill" data-tone="bad">{t('list.late', { n: r.milestones_late })}</span> : null}
          </td>
          <td className="tabular">{num(locale, r.pending_events)}</td>
          {canEdit ? <td><ColAction href={`${root}/${r.id}/edit`} label={t('cards.editOf', { name })}>{t('cards.edit')}</ColAction></td> : null}
        </tr>
      ),
    };
  });
  const columns = [
    { label: t('fields.name') }, { label: t('fields.programme') }, { label: t('fields.place') }, { label: t('fields.status') },
    { label: t('list.units') }, { label: t('list.next') }, { label: t('list.pending') }, ...(canEdit ? [{ label: t('cards.actions') }] : []),
  ];
  const sorts = [
    { id: 'name', label: tc('sortName'), key: 'name', dir: 'asc' as const },
    { id: 'progress', label: t('cards.sortProgress'), key: 'progress', dir: 'asc' as const },
    { id: 'next', label: t('cards.sortNext'), key: 'next', dir: 'asc' as const },
    { id: 'late', label: t('cards.sortLate'), key: 'late', dir: 'desc' as const },
  ];
  return (
    <div className="grid gap-5">
      <ProjNotices done={f.done} error={f.error} />
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">{t('title')}</h1>
          <p className="mt-1 max-w-prose text-sm text-muted">{t('intro')}</p>
        </div>
        {s.permissions.has(PROJ_PERMISSIONS.create)
          ? <Link href={`${root}/new`} className="btn btn-primary"><Icon name="plus" />{t('new.title')}</Link> : null}
      </div>
      {rows.length > 0 ? (
        <div className="agri-kpi-grid" data-testid="proj-kpis">
          <Kpi testId="kpi-projects" label={t('overview.projects')} value={num(locale, o.projects)}
            sub={t('overview.projectsSub', { n: num(locale, o.by_status.find((b) => b.code === 'grounded')?.n ?? 0) })} />
          <Kpi testId="kpi-units" label={t('overview.units')} value={`${num(locale, o.units.achieved)} / ${num(locale, o.units.total)}`}
            sub={t('overview.unitsSub')} />
          <Kpi testId="kpi-delayed" label={t('overview.delayed')} value={num(locale, o.delayed_milestones)} sub={t('overview.delayedSub')} />
          {s.permissions.has(PROJ_PERMISSIONS.eventReview) ? (
            <Kpi testId="kpi-review" label={t('overview.review')} value={num(locale, o.pending_reviews)}
              sub={<Link href={`${root}/review`} className="link">{t('overview.reviewLink')}</Link>} />
          ) : (
            <Kpi testId="kpi-mine" label={t('overview.mine')} value={num(locale, o.pending_mine)} sub={t('overview.mineSub')} />
          )}
        </div>
      ) : null}
      {rows.length > 0 ? (
        <form method="get" className="card filters p-4" role="search" aria-label={t('filters.label')}>
          <div className="grid gap-1.5">
            <label htmlFor="flt-q" className="text-sm font-medium">{t('filters.search')}</label>
            <input id="flt-q" name="q" className="input" defaultValue={f.q ?? ''} />
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="flt-programme" className="text-sm font-medium">{t('fields.programme')}</label>
            <select id="flt-programme" name="programme" className="input" defaultValue={f.programme ?? ''}>
              <option value="">{t('filters.all')}</option>
              {programmes.map(([id, name]) => <option key={id} value={id}>{name}</option>)}
            </select>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="flt-status" className="text-sm font-medium">{t('fields.status')}</label>
            <select id="flt-status" name="status" className="input" defaultValue={f.status ?? ''}>
              <option value="">{t('filters.all')}</option>
              {vocab.canonical.map((c) => <option key={c.code} value={c.code}>{labelOf(locale, c.name_en, c.name_te)}</option>)}
            </select>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="flt-mandal" className="text-sm font-medium">{t('fields.mandal')}</label>
            <select id="flt-mandal" name="mandal" className="input" defaultValue={f.mandal ?? ''}>
              <option value="">{t('filters.all')}</option>
              <option value="district">{t('filters.districtWide')}</option>
              {mandals.map(([id, name]) => <option key={id} value={id}>{name}</option>)}
            </select>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="flt-type" className="text-sm font-medium">{t('fields.type')}</label>
            <select id="flt-type" name="type" className="input" defaultValue={f.type ?? ''}>
              <option value="">{t('filters.all')}</option>
              {types.map(([code, name]) => <option key={code} value={code}>{name}</option>)}
            </select>
          </div>
          <div className="flex flex-wrap gap-2">
            <button type="submit" className="btn btn-primary">{t('filters.apply')}</button>
            {filtered ? <Link href={root} className="btn btn-ghost">{t('filters.clear')}</Link> : null}
          </div>
        </form>
      ) : null}
      {rows.length === 0 ? (
        <EmptyState title={t('list.empty')}><p>{t('list.emptyHint')}</p></EmptyState>
      ) : shown.length === 0 ? (
        <EmptyState title={t('filters.none')}><p>{t('filters.noneHint')}</p></EmptyState>
      ) : (
        <div data-testid="project-table">
          <Collection id="projects" testId="projects" label={t('title')} level={2} search={false} pageSize={9} open="all"
            groups={groups} items={items} columns={columns} sorts={sorts}
            stats={<ColStats items={[{ label: t('cards.shown'), value: num(locale, shown.length) }, { label: t('cards.late'), value: num(locale, shown.filter((r) => r.milestones_late > 0).length) }]} />} />
        </div>
      )}
    </div>
  );
}
