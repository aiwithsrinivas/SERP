import type { Metadata } from 'next';
import type { ReactNode } from 'react';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { AchievementForm, LscForm, LscServiceForm, PlanLineForm } from '@/components/agri/ifc-forms';
import { todayIST } from '@/lib/agri-forms';
import { IFC_PERMISSIONS, monthLabel, placeName } from '@/lib/agri-view';
import { mandalOptions, villageOptions } from '@/server/agri-places';
import { geoUnit } from '@/server/data';
import { clusterLsc, listAchievements, listLscServices, listPlan, oneCluster, requireIfc } from '@/server/ifc';

const FORM_TABS = ['plan', 'achievements', 'lsc'] as const;
type FormTab = (typeof FORM_TABS)[number];
const isFormTab = (v: string): v is FormTab => (FORM_TABS as readonly string[]).includes(v);

function titleKey(tab: FormTab, entry: string): string {
  if (tab === 'lsc') return entry === 'setup' ? 'lsc.setup' : entry === 'new' ? 'lsc.log.add' : 'lsc.log.editTitle';
  if (tab === 'plan') return entry === 'new' ? 'plan.add' : 'plan.editTitle';
  return entry === 'new' ? 'achievements.add' : 'achievements.editTitle';
}

export async function generateMetadata({ params }: { params: Promise<{ tab: string; entry: string }> }): Promise<Metadata> {
  const { tab, entry } = await params;
  const t = await getTranslations('ifc');
  return { title: isFormTab(tab) ? t(titleKey(tab, entry)) : t('title') };
}

/**
 * Add or change one entry of a cluster: a plan line, an achievement, the LSC itself (entry = setup) or an LSC service entry.
 * Needs ifc.cluster.update (else 403); not visible = 404.
 */
// helpKey: ifc.clusters
export default async function ClusterEntryPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string; tab: string; entry: string }>; searchParams: Promise<{ line?: string; month?: string }>;
}) {
  const { district, id, tab, entry } = await params;
  const special = tab === 'lsc' && entry === 'setup';
  if (!isFormTab(tab) || (!special && entry !== 'new' && !uuidSchema.safeParse(entry).success)) notFound();
  const s = await requireIfc(district, IFC_PERMISSIONS.update);
  const [t, locale, cluster, q] = await Promise.all([getTranslations('ifc'), getLocale(), oneCluster(s.be, district, id), searchParams]);
  if (!cluster) notFound();
  const back = `/d/${district}/ifc/clusters/${id}/${tab}`;
  const editing = entry !== 'new' && !special;

  let form: ReactNode;
  if (tab === 'plan') {
    const item = editing ? (await listPlan(s.be, district, id, null, null)).find((r) => r.id === entry) ?? null : null;
    if (editing && !item) notFound();
    const month = q.month && /^\d{4}-\d{2}$/.test(q.month) ? `${q.month}-01` : `${todayIST().slice(0, 7)}-01`;
    form = <PlanLineForm district={district} clusterId={id} item={item} defaultMonth={month} cancelHref={back} />;
  } else if (tab === 'achievements') {
    const [lines, items] = await Promise.all([listPlan(s.be, district, id, null, null), editing ? listAchievements(s.be, district, id) : Promise.resolve([])]);
    const item = editing ? items.find((r) => r.id === entry) ?? null : null;
    if (editing && !item) notFound();
    const options = lines.map((l) => ({
      id: l.id,
      label: `${placeName(locale, l.activity_en, l.activity_te)} · ${monthLabel(locale, l.period_month)}${l.funding_source ? ` · ${l.funding_source}` : ''} (${t(`vocab.unit.${l.target_unit}`)})`,
    }));
    const line = q.line && options.some((o) => o.id === q.line) ? q.line : null;
    form = options.length === 0 ? <p className="text-sm text-muted">{t('achievements.needPlan')}</p>
      : <AchievementForm district={district} clusterId={id} item={item} lines={options} defaultLine={line} cancelHref={back} />;
  } else if (special) {
    const lsc = await clusterLsc(s.be, district, id);
    const place = lsc?.location_unit_id ? await geoUnit(s.be, district, lsc.location_unit_id) : null;
    const mandalId = place ? (place.level === 'village' ? place.parent_id : place.id) : cluster.geo_unit_id;
    const [mandals, villages] = await Promise.all([mandalOptions(s.be, district, locale), villageOptions(s.be, district, mandalId, locale)]);
    form = <LscForm district={district} clusterId={id} item={lsc} mandals={mandals} villages={villages} placeMandalId={mandalId}
      placeVillageId={place?.level === 'village' ? place.id : null} cancelHref={back} />;
  } else {
    const lsc = await clusterLsc(s.be, district, id);
    if (!lsc) notFound();
    const item = editing ? (await listLscServices(s.be, district, id)).find((r) => r.id === entry) ?? null : null;
    if (editing && !item) notFound();
    form = <LscServiceForm district={district} clusterId={id} lscId={lsc.id} item={item} cancelHref={back} />;
  }
  return (
    <section className="card grid max-w-5xl gap-4 p-4" aria-labelledby="entry-title">
      <h2 id="entry-title" className="font-semibold">{t(titleKey(tab, entry))}</h2>
      {form}
    </section>
  );
}
