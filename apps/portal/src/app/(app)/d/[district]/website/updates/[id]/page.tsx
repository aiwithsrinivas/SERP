import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { ItemDetail } from '@/components/website/item-detail';
import { PostForm } from '@/components/website/post-form';
import { localName } from '@/lib/names';
import { todayIST } from '@/lib/website-forms';
import { canEdit, pickText } from '@/lib/website-view';
import { districtGeo } from '@/server/data';
import { listPosts, requireWebsite } from '@/server/website';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('website'))('updates.title') };
}

/** One update. RLS: not visible = 404. */
// helpKey: content.website
export default async function UpdatePage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<{ saved?: string; done?: string; error?: string }>;
}) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireWebsite(district);
  const [locale, rows, units, q] = await Promise.all([getLocale(), listPosts(s.be, district, id), districtGeo(s.be, district, null), searchParams]);
  const item = rows[0];
  if (!item) notFound();
  const mandals = units.filter((u) => u.level === 'mandal').map((m) => ({ id: m.id, name: localName(locale, m.name_en, m.name_te) }));
  return (
    <ItemDetail s={s} district={district} type="post" id={item.id} title={pickText(locale, item.title_en, item.title_te)} status={item.status}
      saved={q.saved} done={q.done} error={q.error}
      form={<PostForm key={`${item.id}-${item.row_version}`} district={district} item={item} readOnly={!canEdit(s.permissions, item.status)}
        areaOnly={!s.overview.can.create_district} mandals={mandals} today={todayIST()} />} />
  );
}
