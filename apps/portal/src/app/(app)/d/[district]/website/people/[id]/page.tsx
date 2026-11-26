import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { ItemDetail } from '@/components/website/item-detail';
import { PersonForm } from '@/components/website/person-form';
import { canEdit, pickText } from '@/lib/website-view';
import { listPeople, requireWebsite } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('people.title') };
}

/** One who's-who entry. RLS: not visible = 404. */
// helpKey: content.website
export default async function PersonPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<{ saved?: string; done?: string; error?: string }>;
}) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireWebsite(district);
  const [locale, rows, q] = await Promise.all([getLocale(), listPeople(s.be, district, id), searchParams]);
  const item = rows[0];
  if (!item) notFound();
  return (
    <ItemDetail s={s} district={district} type="person" id={item.id} title={pickText(locale, item.designation_en, item.designation_te)}
      status={item.status} saved={q.saved} done={q.done} error={q.error}
      form={<PersonForm key={`${item.id}-${item.row_version}`} district={district} item={item} readOnly={!canEdit(s.permissions, item.status)} />} />
  );
}
