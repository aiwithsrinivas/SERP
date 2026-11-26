import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { ItemDetail } from '@/components/website/item-detail';
import { OfficeForm } from '@/components/website/office-form';
import { localName } from '@/lib/names';
import { canEdit, pickText } from '@/lib/website-view';
import { districtGeo } from '@/server/data';
import { listOffices, requireWebsite } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('offices.title') };
}

/** One office: workflow, details (editable when the permission and status allow it) and history. RLS: not visible = 404. */
// helpKey: content.website
export default async function OfficePage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<{ saved?: string; done?: string; error?: string }>;
}) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireWebsite(district);
  const [locale, rows, units, q] = await Promise.all([getLocale(), listOffices(s.be, district, id), districtGeo(s.be, district, null), searchParams]);
  const item = rows[0];
  if (!item) notFound();
  const mandals = units.filter((u) => u.level === 'mandal').map((m) => ({ id: m.id, name: localName(locale, m.name_en, m.name_te) }));
  return (
    <ItemDetail s={s} district={district} type="office" id={item.id} title={pickText(locale, item.name_en, item.name_te)} status={item.status}
      saved={q.saved} done={q.done} error={q.error}
      form={<OfficeForm key={`${item.id}-${item.row_version}`} district={district} item={item} readOnly={!canEdit(s.permissions, item.status)}
        areaOnly={!s.overview.can.create_district} mandals={mandals} />} />
  );
}
