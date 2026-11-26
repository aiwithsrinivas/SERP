import { randomUUID } from 'node:crypto';
import type { Metadata } from 'next';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import type { ReactNode } from 'react';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import {
  ENTERPRISE_SHG_ROLE, LINK_OBJECT_TYPES, LINK_ROLES, institutionLinkRole, unitKindsOf, type LinkObjectType,
} from '@serp/db/projects';
import { AssignmentForm, EventForm, LinkForm, UnitForm } from '@/components/projects/project-forms';
import { UnitRecord } from '@/components/projects/unit-record';
import { ProjNotices } from '@/components/projects/proj-view';
import { permissionOf } from '@/lib/nav';
import { labelOf, PROJ_PERMISSIONS, unitTitle } from '@/lib/projects-view';
import { linkPicker } from '@/server/agri-links';
import { mandalOptions } from '@/server/agri-places';
import { listCentres } from '@/server/chc';
import { listClusters } from '@/server/ifc';
import { programmeOptions, reasonOptions, staffOptions, stageChoices } from '@/server/projects-options';
import { listAssignments, listLegs, oneProject, oneUnit, projVocab, requireProjects } from '@/server/projects';

const TABS = ['units', 'timeline', 'team', 'links'] as const;
type EntryTab = (typeof TABS)[number];
const isTab = (v: string): v is EntryTab => (TABS as readonly string[]).includes(v);

export async function generateMetadata({ params }: { params: Promise<{ tab: string; entry: string }> }): Promise<Metadata> {
  const { tab, entry } = await params;
  const t = await getTranslations('projects');
  if (!isTab(tab)) return { title: t('title') };
  if (tab === 'units' && entry !== 'new') return { title: t('unit.title') };
  return { title: t(`entry.${tab}`) };
}

/**
 * Entries below a project's tab: add a unit (units/new) or open one (units/{id}); record a project update (timeline/new);
 * add or change an assignment (team/new, team/{id}); add a link (links/new, type and role first). Each needs its own
 * permission (else 403); not visible = 404.
 */
// helpKey: projects.register
export default async function ProjectEntryPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string; tab: string; entry: string }>;
  searchParams: Promise<{ type?: string; role?: string; saved?: string; done?: string; error?: string }>;
}) {
  const { district, id, tab, entry } = await params;
  const q = await searchParams;
  if (!isTab(tab) || (entry !== 'new' && !uuidSchema.safeParse(entry).success)) notFound();
  if ((tab === 'timeline' || tab === 'links') && entry !== 'new') notFound();
  const permission = tab === 'units' ? (entry === 'new' ? PROJ_PERMISSIONS.unitCreate : PROJ_PERMISSIONS.unitRead)
    : tab === 'timeline' ? PROJ_PERMISSIONS.eventCreate : PROJ_PERMISSIONS.update;
  const s = await requireProjects(district, permission);
  const [t, locale, p, vocab] = await Promise.all([getTranslations('projects'), getLocale(), oneProject(s.be, district, id), projVocab(s.be)]);
  if (!p) notFound();
  const base = `/d/${district}/projects/${id}`;
  let title: string;
  let body: ReactNode;

  if (tab === 'units' && entry !== 'new') {
    const unit = await oneUnit(s.be, district, entry);
    if (!unit || unit.project_id !== id) notFound();
    return (
      <div className="grid gap-4">
        <ProjNotices saved={q.saved} done={q.done} error={q.error} />
        <nav aria-label={t('breadcrumb')} className="text-sm"><Link href={`${base}/units`} className="link">{t('backTo', { section: t('record.tabs.units') })}</Link></nav>
        <h2 className="text-lg font-semibold" data-testid="unit-title">{unitTitle(unit)}</h2>
        <UnitRecord be={s.be} district={district} permissions={s.permissions} project={p} unit={unit} vocab={vocab} base={`${base}/units/${unit.id}`}
          editHref={s.permissions.has(PROJ_PERMISSIONS.unitUpdate) ? `${base}/units/${unit.id}/edit` : null} returnTo="unit" />
      </div>
    );
  }

  if (tab === 'units') {
    title = t('entry.units');
    const kinds = unitKindsOf(p.template);
    const [mandals, programmes, shg] = await Promise.all([
      mandalOptions(s.be, district, locale), programmeOptions(vocab, locale),
      linkPicker(s.be, district, locale, institutionLinkRole(ENTERPRISE_SHG_ROLE), null, t('links.notVisible')),
    ]);
    body = (
      <UnitForm district={district} locale={locale} projectId={id} template={p.template} kinds={kinds} item={null} mandals={mandals} villages={[]}
        placeMandalId={null} placeVillageId={null} programmes={programmes} shg={shg} shgRole={institutionLinkRole(ENTERPRISE_SHG_ROLE)}
        returnTo="project" cancelHref={`${base}/units`} />
    );
  } else if (tab === 'timeline') {
    title = t('entry.timeline');
    const [choices, legs] = await Promise.all([
      stageChoices(p.template, 'project', p.stage_code, p.progress_stage_code, vocab, locale), listLegs(s.be, district, id),
    ]);
    const kinds = legs.length > 1 ? ['status_change', 'progress_update', 'issue', 'handover'] : ['status_change', 'progress_update', 'issue'];
    body = (
      <EventForm district={district} projectId={id} unitId={null} kinds={kinds} stages={choices} reasons={reasonOptions(vocab, locale)}
        legs={legs.map((l) => ({ value: l.id, label: labelOf(locale, l.name_en, l.name_te) }))} clientUuid={randomUUID()} returnTo="project"
        cancelHref={`${base}/timeline`} />
    );
  } else if (tab === 'team') {
    const item = entry === 'new' ? null : (await listAssignments(s.be, district, id)).find((a) => a.id === entry) ?? null;
    if (entry !== 'new' && !item) notFound();
    title = item ? t('team.editTitle') : t('entry.team');
    const [legs, staff] = await Promise.all([listLegs(s.be, district, id), staffOptions(s.be, district, locale)]);
    body = (
      <AssignmentForm district={district} projectId={id} legs={legs.map((l) => ({ value: l.id, label: labelOf(locale, l.name_en, l.name_te) }))}
        staff={staff} item={item} cancelHref={`${base}/team`} />
    );
  } else {
    title = t('entry.links');
    const type = (LINK_OBJECT_TYPES as readonly string[]).includes(q.type ?? '') ? q.type as LinkObjectType : null;
    const roles = type ? (LINK_ROLES[type] as readonly string[]).filter((r) => r !== ENTERPRISE_SHG_ROLE) : [];
    const role = type && roles.includes(q.role ?? '') ? q.role! : null;
    if (!type || !role) {
      body = (
        <form method="get" className="grid gap-4 sm:grid-cols-3 sm:items-end" data-testid="link-step">
          <div className="grid gap-1.5">
            <label htmlFor="lk-type" className="text-sm font-medium">{t('links.type')}</label>
            <select id="lk-type" name="type" className="input" defaultValue={type ?? ''}>
              {LINK_OBJECT_TYPES.map((x) => <option key={x} value={x}>{t(`vocab.linkType.${x}`)}</option>)}
            </select>
          </div>
          <div className="grid gap-1.5">
            <label htmlFor="lk-role" className="text-sm font-medium">{t('fields.role')}</label>
            <select id="lk-role" name="role" className="input" defaultValue={role ?? ''}>
              {LINK_OBJECT_TYPES.map((x) => (
                <optgroup key={x} label={t(`vocab.linkType.${x}`)}>
                  {(LINK_ROLES[x] as readonly string[]).filter((r) => r !== ENTERPRISE_SHG_ROLE).map((r) => <option key={`${x}-${r}`} value={r}>{t(`vocab.linkRole.${r}`)}</option>)}
                </optgroup>
              ))}
            </select>
          </div>
          <button type="submit" className="btn btn-primary w-fit">{t('links.continue')}</button>
          {q.type && !role ? <p className="text-sm text-muted sm:col-span-3">{t('links.roleMismatch')}</p> : null}
        </form>
      );
    } else {
      let options: { value: string; label: string }[] = [];
      if (type === 'programme') options = await programmeOptions(vocab, locale);
      if (type === 'ifc_cluster' && s.permissions.has(permissionOf('ifc.clusters'))) {
        options = (await listClusters(s.be, district)).map((c) => ({ value: c.id, label: `${c.cluster_code} · ${labelOf(locale, c.name_en, c.name_te)}` }));
      }
      if (type === 'chc_centre' && s.permissions.has(permissionOf('chc.centres'))) {
        options = (await listCentres(s.be, district)).map((c) => ({ value: c.id, label: labelOf(locale, c.name_en, c.name_te) }));
      }
      const [mandals, institution] = await Promise.all([
        type === 'geo_unit' ? mandalOptions(s.be, district, locale) : Promise.resolve([]),
        type === 'institution' ? linkPicker(s.be, district, locale, institutionLinkRole(role), null, t('links.notVisible')) : Promise.resolve(null),
      ]);
      body = (
        <LinkForm district={district} projectId={id} unitId={null} objectType={type} role={role} options={options} mandals={mandals}
          institution={institution ? { initial: institution.initial, linkRole: institutionLinkRole(role) } : null} cancelHref={`${base}/links`} />
      );
    }
  }
  return (
    <section className="card grid max-w-5xl gap-4 p-4" aria-labelledby="entry-title">
      <h2 id="entry-title" className="font-semibold">{title}</h2>
      {body}
    </section>
  );
}
