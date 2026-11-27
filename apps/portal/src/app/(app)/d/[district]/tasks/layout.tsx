import type { ReactNode } from 'react';
import { getTranslations } from 'next-intl/server';
import { SectionNav } from '@/components/agri/section-nav';
import { SectionMessages } from '@/components/client-messages';
import { requireTasks } from '@/server/work';

/**
 * Tasks (CORE_FOUNDATION §14.7, tasks slice 1). Needs work.task.mine in this district (else 403). The tabs follow the can
 * flags of portal.work_overview (permission codes and delegation, computed in the database); RLS and the guards of work.*
 * decide every row and step (DATABASE_DESIGN §8.1.1).
 */
// helpKey: tasks.my-tasks
export default async function TasksLayout({ children, params }: { children: ReactNode; params: Promise<{ district: string }> }) {
  const { district } = await params;
  const s = await requireTasks(district);
  const t = await getTranslations('tasks');
  const root = `/d/${district}/tasks`;
  const can = s.overview.can;
  const items = [{ href: root, label: t('tabs.mine'), exact: true }];
  if (can.read) items.push({ href: `${root}/board`, label: t('tabs.board'), exact: false });
  if (can.templates_read) items.push({ href: `${root}/templates`, label: t('tabs.templates'), exact: false });
  if (can.rules_read) items.push({ href: `${root}/rules`, label: t('tabs.rules'), exact: false });
  return (
    <SectionMessages section="tasks">
      <div className="grid gap-5" data-help-key="tasks.my-tasks">
        <SectionNav label={t('tabsLabel')} items={items} testId="task-tabs" />
        {children}
      </div>
    </SectionMessages>
  );
}
