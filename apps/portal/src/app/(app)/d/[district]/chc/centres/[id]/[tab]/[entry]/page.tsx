import type { Metadata } from 'next';
import type { ReactNode } from 'react';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { EquipmentForm, HireForm, MaintenanceForm, RateForm } from '@/components/agri/chc-forms';
import { CHC_PERMISSIONS } from '@/lib/agri-view';
import { mandalOptions, villageOptions } from '@/server/agri-places';
import { listEquipment, listHires, listMaintenance, listRates, oneCentre, requireChc } from '@/server/chc';
import { geoUnit } from '@/server/data';

const FORM_TABS = ['equipment', 'rates', 'hires', 'maintenance'] as const;
type FormTab = (typeof FORM_TABS)[number];
const isFormTab = (v: string): v is FormTab => (FORM_TABS as readonly string[]).includes(v);

export async function generateMetadata({ params }: { params: Promise<{ tab: string; entry: string }> }): Promise<Metadata> {
  const { tab, entry } = await params;
  const t = await getTranslations('chc');
  if (!isFormTab(tab)) return { title: t('title') };
  return { title: entry === 'new' ? t(`${tab}.add`) : t(`${tab}.editTitle`) };
}

/** Add (entry = new) or change one register entry of a centre. Needs chc.centre.update (else 403); not visible = 404. */
// helpKey: chc.centres
export default async function CentreEntryPage({ params }: { params: Promise<{ district: string; id: string; tab: string; entry: string }> }) {
  const { district, id, tab, entry } = await params;
  if (!isFormTab(tab) || (entry !== 'new' && !uuidSchema.safeParse(entry).success)) notFound();
  const s = await requireChc(district, CHC_PERMISSIONS.update);
  const [t, locale, centre] = await Promise.all([getTranslations('chc'), getLocale(), oneCentre(s.be, district, id)]);
  if (!centre) notFound();
  const back = `/d/${district}/chc/centres/${id}/${tab}`;
  const editing = entry !== 'new';
  const equipment = async () => (await listEquipment(s.be, district, id)).map((e) => ({ id: e.id, label: e.label }));

  let form: ReactNode;
  if (tab === 'equipment') {
    const item = editing ? (await listEquipment(s.be, district, id)).find((r) => r.id === entry) ?? null : null;
    if (editing && !item) notFound();
    form = <EquipmentForm district={district} centreId={id} item={item} cancelHref={back} />;
  } else if (tab === 'rates') {
    const item = editing ? (await listRates(s.be, district, id)).find((r) => r.id === entry) ?? null : null;
    if (editing && !item) notFound();
    form = <RateForm district={district} centreId={id} item={item} cancelHref={back} />;
  } else if (tab === 'hires') {
    const item = editing ? (await listHires(s.be, district, id)).find((r) => r.id === entry) ?? null : null;
    if (editing && !item) notFound();
    // The hirer's mandal: the village's parent when editing, else the centre's mandal.
    const mandalId = item?.requester_village_id
      ? (await geoUnit(s.be, district, item.requester_village_id))?.parent_id ?? null
      : centre.mandal_id;
    const [mandals, villages, eq] = await Promise.all([mandalOptions(s.be, district, locale), villageOptions(s.be, district, mandalId, locale), equipment()]);
    form = <HireForm district={district} centreId={id} item={item} equipment={eq} mandals={mandals} villages={villages} placeMandalId={mandalId} cancelHref={back} />;
  } else {
    const item = editing ? (await listMaintenance(s.be, district, id)).find((r) => r.id === entry) ?? null : null;
    if (editing && !item) notFound();
    form = <MaintenanceForm district={district} centreId={id} item={item} equipment={await equipment()} cancelHref={back} />;
  }
  return (
    <section className="card grid max-w-5xl gap-4 p-4" aria-labelledby="entry-title">
      <h2 id="entry-title" className="font-semibold">{editing ? t(`${tab}.editTitle`) : t(`${tab}.add`)}</h2>
      {form}
    </section>
  );
}
