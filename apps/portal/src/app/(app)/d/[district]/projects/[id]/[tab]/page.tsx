import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import type { ReactNode } from 'react';
import { Suspense } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { PROJECT_TABS, type ProjectTab } from '@serp/db/projects';
import { EmptyState } from '@/components/empty-state';
import { LoadingBlock } from '@/components/loading-block';
import { ScrollRegion } from '@/components/agri/scroll-region';
import { Collection, type CollectionItem } from '@/components/collection/collection';
import { ColAction, ColCard } from '@/components/collection/parts';
import { DelayReasonForm, EndLinkButton } from '@/components/projects/proj-actions';
import { EventTimeline, ProjNotices, StatusChip } from '@/components/projects/proj-view';
import { num, rupees } from '@/lib/agri-view';
import { formatDay } from '@/lib/names';
import { canonicalTone, labelOf, milestoneTone, PROJ_PERMISSIONS, unitTitle } from '@/lib/projects-view';
import { canonicalLabel, reasonOptions } from '@/server/projects-options';
import {
  listAssignments, listEvents, listLinks, listMilestones, listUnits, oneProject, projVocab, requireProjects, type ProjSession,
} from '@/server/projects';

const isTab = (v: string): v is ProjectTab => (PROJECT_TABS as readonly string[]).includes(v);

export async function generateMetadata({ params }: { params: Promise<{ tab: string }> }): Promise<Metadata> {
  const { tab } = await params;
  const t = await getTranslations('projects');
  return { title: isTab(tab) ? t(`record.tabs.${tab}`) : t('title') };
}

/** One tab of a project's record: units, milestones (planned vs actual, delay reasons), timeline, team (assignments), links. */
// helpKey: projects.register
export default async function ProjectTabPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string; tab: string }>; searchParams: Promise<{ saved?: string; done?: string; error?: string }>;
}) {
  const { district, id, tab } = await params;
  if (!isTab(tab)) notFound();
  const s = await requireProjects(district);
  return <Suspense fallback={<LoadingBlock />}><Tab s={s} district={district} id={id} tab={tab} q={await searchParams} /></Suspense>;
}

async function Tab({ s, district, id, tab, q }: { s: ProjSession; district: string; id: string; tab: ProjectTab; q: { saved?: string; done?: string; error?: string } }) {
  const [t, locale, p, vocab] = await Promise.all([getTranslations('projects'), getLocale(), oneProject(s.be, district, id), projVocab(s.be)]);
  if (!p) notFound();
  const base = `/d/${district}/projects/${id}`;
  const dash = '—';
  const can = (code: string) => s.permissions.has(code);
  let body: ReactNode;
  let action: ReactNode = null;

  if (tab === 'units') {
    const units = await listUnits(s.be, district, id, null, null);
    if (can(PROJ_PERMISSIONS.unitCreate)) action = <Link href={`${base}/units/new`} className="btn btn-primary btn-sm">{t('unit.add')}</Link>;
    // Many units per project (a cluster of enterprises): cards grouped by status, the first ones shown, "Show all" in place.
    const canEdit = can(PROJ_PERMISSIONS.unitUpdate);
    const order = [...vocab.canonical.map((c) => c.code), ...units.map((u) => u.canonical_status)];
    const groups = [...new Set(order)].filter((code) => units.some((u) => u.canonical_status === code)).map((code) => ({
      id: code, title: canonicalLabel(vocab, code, locale), subtitle: t('unit.caption', { n: units.filter((u) => u.canonical_status === code).length }),
    }));
    const items: CollectionItem[] = units.map((u) => {
      const title = unitTitle(u);
      const place = labelOf(locale, u.place_name_en, u.place_name_te);
      const stage = labelOf(locale, u.stage_name_en, u.stage_name_te) || u.stage_code;
      return {
        id: u.id,
        group: u.canonical_status,
        search: [title, u.code, place, u.sector_name_en ?? ''].join(' '),
        sort: { name: title, credit: u.credit_amount },
        card: (
          <ColCard testId="unit-card" title={title} href={`${base}/units/${u.id}`} titleNote={t(`vocab.unitKind.${u.unit_kind}`)}
            tone={canonicalTone(u.canonical_status) ?? 'info'} chips={<StatusChip code={u.canonical_status} label={stage} />}
            meta={<>
              <span>{place}{u.place_level === 'village' ? ` · ${labelOf(locale, u.mandal_name_en, u.mandal_name_te)}` : ''}</span>
              <span>{t('fields.sector')}: {u.sector_code ? labelOf(locale, u.sector_name_en, u.sector_name_te) : dash}</span>
            </>}
            value={rupees(locale, u.credit_amount)} valueNote={t('fields.creditAmount')}
            footer={u.pending_events > 0 ? <span>{t('unit.pending', { n: u.pending_events })}</span> : null}
            actions={canEdit ? <ColAction href={`${base}/units/${u.id}/edit`} testId="unit-edit" label={t('cards.editOf', { name: title })}>{t('cards.edit')}</ColAction> : null} />
        ),
        row: (
          <tr>
            <td>
              <Link href={`${base}/units/${u.id}`} className="link font-medium">{title}</Link>
              <span className="block text-xs text-muted">{t(`vocab.unitKind.${u.unit_kind}`)}</span>
            </td>
            <td>{place}{u.place_level === 'village' ? <span className="block text-xs text-muted">{labelOf(locale, u.mandal_name_en, u.mandal_name_te)}</span> : null}</td>
            <td>
              <StatusChip code={u.canonical_status} label={canonicalLabel(vocab, u.canonical_status, locale)} />
              <span className="block text-xs text-muted">{stage}</span>
            </td>
            <td>{u.sector_code ? labelOf(locale, u.sector_name_en, u.sector_name_te) : dash}</td>
            <td className="tabular">{rupees(locale, u.credit_amount)}</td>
            <td className="tabular">{num(locale, u.pending_events)}</td>
            {canEdit ? <td><ColAction href={`${base}/units/${u.id}/edit`} label={t('cards.editOf', { name: title })}>{t('cards.edit')}</ColAction></td> : null}
          </tr>
        ),
      };
    });
    body = units.length === 0 ? <EmptyState title={t('unit.empty')}><p>{t('unit.emptyHint')}</p></EmptyState> : (
      <div data-testid="unit-table">
        <Collection id="project-units" testId="units" label={t('record.tabs.units')} level={3} pageSize={9} open="all" search={units.length > 9}
          groups={groups} items={items}
          columns={[
            { label: t('fields.unit') }, { label: t('fields.place') }, { label: t('fields.status') }, { label: t('fields.sector') },
            { label: t('fields.creditAmount') }, { label: t('list.pending') }, ...(canEdit ? [{ label: t('cards.actions') }] : []),
          ]}
          sorts={[
            { id: 'name', label: t('cards.sortName'), key: 'name', dir: 'asc' },
            { id: 'credit', label: t('cards.sortCredit'), key: 'credit', dir: 'desc' },
          ]} />
      </div>
    );
  } else if (tab === 'milestones') {
    const rows = await listMilestones(s.be, district, id, null);
    const canReason = can(PROJ_PERMISSIONS.update);
    body = rows.length === 0 ? <EmptyState title={t('milestones.none')} /> : (
      <ScrollRegion label={t('record.tabs.milestones')}>
        <table className="data-table" data-testid="milestone-table">
          <thead>
            <tr>
              <th scope="col">{t('fields.milestone')}</th><th scope="col">{t('milestones.plannedCol')}</th><th scope="col">{t('milestones.actualCol')}</th>
              <th scope="col">{t('fields.status')}</th><th scope="col">{t('fields.reason')}</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((m) => {
              const late = m.state === 'reached_late' || m.state === 'overdue';
              return (
                <tr key={m.id}>
                  <td>{labelOf(locale, m.name_en, m.name_te)}{m.leg_name_en ? <span className="block text-xs text-muted">{labelOf(locale, m.leg_name_en, m.leg_name_te)}</span> : null}</td>
                  <td>{m.planned_on ? formatDay(locale, m.planned_on) : t('milestones.noPlan')}</td>
                  <td>{m.actual_on ? formatDay(locale, m.actual_on) : dash}</td>
                  <td>
                    <span className="pill" data-tone={milestoneTone(m.state)}>{t(`vocab.milestone.${m.state}`)}</span>
                    {m.days_late ? <span className="block text-xs">{t('milestones.daysLate', { n: m.days_late })}</span> : null}
                  </td>
                  <td>
                    {m.delay_reason_code ? labelOf(locale, m.delay_reason_name_en, m.delay_reason_name_te) : late ? <span className="text-muted">{t('milestones.reasonNeeded')}</span> : dash}
                    {m.delay_note ? <span className="block text-xs text-muted">{m.delay_note}</span> : null}
                    {late && canReason ? (
                      <DelayReasonForm district={district} milestoneId={m.id} back={`${base}/milestones`} title={labelOf(locale, m.name_en, m.name_te)}
                        reasons={reasonOptions(vocab, locale)} current={m.delay_reason_code} note={m.delay_note} />
                    ) : null}
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </ScrollRegion>
    );
  } else if (tab === 'timeline') {
    const rows = await listEvents(s.be, district, id, null);
    if (can(PROJ_PERMISSIONS.eventCreate)) action = <Link href={`${base}/timeline/new`} className="btn btn-primary btn-sm">{t('event.add')}</Link>;
    body = <section className="card p-4"><EventTimeline rows={rows} template={p.template} testId="timeline" /></section>;
  } else if (tab === 'team') {
    const rows = await listAssignments(s.be, district, id);
    if (can(PROJ_PERMISSIONS.update)) action = <Link href={`${base}/team/new`} className="btn btn-primary btn-sm">{t('team.add')}</Link>;
    body = rows.length === 0 ? <EmptyState title={t('team.empty')}><p>{t('team.emptyHint')}</p></EmptyState> : (
      <ScrollRegion label={t('record.tabs.team')}>
        <table className="data-table" data-testid="team-table">
          <thead>
            <tr>
              <th scope="col">{t('fields.person')}</th><th scope="col">{t('fields.role')}</th><th scope="col">{t('fields.leg')}</th>
              <th scope="col">{t('team.period')}</th><th scope="col"><span className="sr-only">{t('team.actions')}</span></th>
            </tr>
          </thead>
          <tbody>
            {rows.map((a) => (
              <tr key={a.id}>
                <td>{a.assignee_name ?? t('team.notVisible')}{a.is_current ? null : <span className="block text-xs text-muted">{t('team.ended')}</span>}</td>
                <td>{t(`vocab.role.${a.role}`)}</td>
                <td>{a.leg_id ? labelOf(locale, a.leg_name_en, a.leg_name_te) : t('team.wholeProject')}</td>
                <td>{formatDay(locale, a.valid_from)} – {a.valid_to ? formatDay(locale, a.valid_to) : t('team.open')}</td>
                <td>{can(PROJ_PERMISSIONS.update) && a.is_current
                  ? <Link href={`${base}/team/${a.id}`} className="btn btn-ghost btn-sm" aria-label={t('team.editLabel', { name: a.assignee_name ?? '' })}>{t('team.edit')}</Link> : null}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </ScrollRegion>
    );
  } else {
    const rows = await listLinks(s.be, district, id, null);
    if (can(PROJ_PERMISSIONS.update)) action = <Link href={`${base}/links/new`} className="btn btn-primary btn-sm">{t('links.add')}</Link>;
    body = rows.length === 0 ? <EmptyState title={t('links.empty')}><p>{t('links.emptyHint')}</p></EmptyState> : (
      <ScrollRegion label={t('record.tabs.links')}>
        <table className="data-table" data-testid="link-table">
          <thead>
            <tr>
              <th scope="col">{t('links.object')}</th><th scope="col">{t('fields.role')}</th><th scope="col">{t('team.period')}</th>
              <th scope="col"><span className="sr-only">{t('team.actions')}</span></th>
            </tr>
          </thead>
          <tbody>
            {rows.map((k) => {
              const name = labelOf(locale, k.object_name_en, k.object_name_te) || t('links.notVisible');
              return (
                <tr key={k.id}>
                  <td>
                    <span className="font-medium">{name}</span>
                    <span className="block text-xs text-muted">{t(`vocab.linkType.${k.object_type}`)}{k.object_code ? ` · ${k.object_code}` : ''}</span>
                  </td>
                  <td>{t(`vocab.linkRole.${k.role}`)}{k.members_covered !== null ? <span className="block text-xs text-muted">{t('links.members', { n: k.members_covered })}</span> : null}</td>
                  <td>{formatDay(locale, k.valid_from)} – {k.valid_to ? formatDay(locale, k.valid_to) : t('team.open')}</td>
                  <td>{k.is_current && can(PROJ_PERMISSIONS.update)
                    ? <EndLinkButton district={district} id={k.id} back={`${base}/links`} title={name} /> : !k.is_current ? <span className="text-xs text-muted">{t('links.ended')}</span> : null}</td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </ScrollRegion>
    );
  }
  return (
    <div className="grid gap-4">
      <ProjNotices saved={q.saved} done={q.done} error={q.error} />
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h2 className="text-lg font-semibold">{t(`record.tabs.${tab}`)}</h2>
        {action}
      </div>
      {body}
    </div>
  );
}
