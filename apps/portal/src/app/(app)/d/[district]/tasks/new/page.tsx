import type { Metadata } from 'next';
import { forbidden } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { TaskForm } from '@/components/work/task-forms';
import { BackLink } from '@/components/work/work-view';
import { todayIST } from '@/lib/work-forms';
import { mandalOptions } from '@/server/agri-places';
import { staffOptions } from '@/server/projects-options';
import { requireTasks } from '@/server/work';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('tasks'))('new.title') };
}

/**
 * New manual task: title (en + te), details, due date, priority, place (district-wide, a mandal or a village) and the owner
 * (you, or a person of the district you may see). Needs work.task.create (else 403); the database checks the place is in the
 * caller's scope and the owner holds a role with tasks.
 */
// helpKey: tasks.my-tasks
export default async function NewTaskPage({ params }: { params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireTasks(district);
  if (!s.overview.can.create) forbidden();
  const [t, locale] = await Promise.all([getTranslations('tasks'), getLocale()]);
  const [mandals, staff] = await Promise.all([mandalOptions(s.be, district, locale), staffOptions(s.be, district, locale)]);
  const me = s.session.userId;
  const people = [{ value: me, label: t('owner.you') }, ...staff.filter((p) => p.value !== me)];
  const back = `/d/${district}/tasks`;
  return (
    <div className="grid max-w-4xl gap-5">
      <BackLink href={back} label={t('backTo', { section: t('tabs.mine') })} />
      <h1 className="text-2xl font-semibold">{t('new.title')}</h1>
      <p className="max-w-prose text-sm text-muted">{t('new.intro')}</p>
      <div className="card p-4">
        <TaskForm district={district} item={null} mandals={mandals} villages={[]} placeMandalId={null} placeVillageId={null}
          districtUnitId={s.overview.district_unit_id ?? ''} people={people} me={me} today={todayIST()} cancelHref={back} />
      </div>
    </div>
  );
}
