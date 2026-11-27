import type { Metadata } from 'next';
import { forbidden, notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import { TaskForm } from '@/components/work/task-forms';
import { BackLink } from '@/components/work/work-view';
import { todayIST } from '@/lib/work-forms';
import { taskTitle } from '@/lib/work-view';
import { mandalOptions, villageOptions } from '@/server/agri-places';
import { oneTask, requireTasks } from '@/server/work';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('tasks'))('edit.title') };
}

/** Change a task's title, details, due date, priority and place (the row's can_update, i.e. work.task.update over its place). */
// helpKey: tasks.my-tasks
export default async function EditTaskPage({ params }: { params: Promise<{ district: string; id: string }> }) {
  const { district, id } = await params;
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireTasks(district);
  const [t, locale, task] = await Promise.all([getTranslations('tasks'), getLocale(), oneTask(s.be, district, id)]);
  if (!task) notFound();
  if (!task.can_update) forbidden();
  const mandalId = task.mandal_id;
  const villageId = task.place_level === 'village' ? task.geo_unit_id : null;
  const [mandals, villages] = await Promise.all([mandalOptions(s.be, district, locale), villageOptions(s.be, district, mandalId, locale)]);
  const back = `/d/${district}/tasks/${id}`;
  return (
    <div className="grid max-w-4xl gap-5">
      <BackLink href={back} label={t('backTo', { section: taskTitle(locale, task) })} />
      <h1 className="text-2xl font-semibold">{t('edit.title')}</h1>
      <div className="card p-4">
        <TaskForm district={district} item={task} mandals={mandals} villages={villages} placeMandalId={mandalId} placeVillageId={villageId}
          districtUnitId={s.overview.district_unit_id ?? ''} people={[]} me={s.session.userId} today={todayIST()} cancelHref={back} />
      </div>
    </div>
  );
}
