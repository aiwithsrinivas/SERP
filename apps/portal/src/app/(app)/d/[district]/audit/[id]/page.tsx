import type { Metadata } from 'next';
import Link from 'next/link';
import type { ReactNode } from 'react';
import { notFound } from 'next/navigation';
import { getLocale, getTranslations } from 'next-intl/server';
import { uuidSchema } from '@serp/auth';
import type { AuditEvent } from '@serp/db/audit';
import { DiffTable } from '@/components/audit/diff-table';
import { Notice } from '@/components/notice';
import { recordHref } from '@/lib/audit-view';
import { auditEvent, requireAudit } from '@/server/audit';

export async function generateMetadata(): Promise<Metadata> {
  return { title: (await getTranslations('audit'))('detail.title') };
}

/** One audit event: who, when, what, the roles held at the time, the full field-level diff (masked) and a link to the record. */
// helpKey: core.audit
export default async function AuditEventPage({ params, searchParams }: {
  params: Promise<{ district: string; id: string }>; searchParams: Promise<{ all?: string }>;
}) {
  const [{ district, id }, q] = await Promise.all([params, searchParams]);
  if (!uuidSchema.safeParse(id).success) notFound();
  const s = await requireAudit(district);
  const [t, locale] = await Promise.all([getTranslations('audit'), getLocale()]);
  let ev: AuditEvent | null;
  try {
    ev = await auditEvent(s.be, district, id, q.all === '1');
  } catch {
    return <Notice tone="error">{t('errors.unavailable')}</Notice>;
  }
  if (!ev) notFound();
  const fmt = new Intl.DateTimeFormat(locale === 'te' ? 'te-IN' : 'en-IN', { dateStyle: 'full', timeStyle: 'medium', timeZone: 'Asia/Kolkata' });
  const action = t.has(`actions.${ev.action}`) ? t(`actions.${ev.action}`) : ev.action;
  const record = recordHref(ev.district_code, ev);
  const who = ev.actor_user_id === null ? t('actorSystem') : ev.actor_name ?? t('actorHidden');
  const row = (label: string, value: ReactNode) => (
    <div className="au-dl-row"><dt className="text-xs font-semibold uppercase text-muted">{label}</dt><dd className="text-sm">{value}</dd></div>
  );
  return (
    <div className="grid max-w-4xl gap-5" data-testid="audit-event">
      <nav aria-label={t('breadcrumb')} className="text-sm">
        <Link className="link" href={`/d/${district}/audit${q.all === '1' ? '?all=1' : ''}`}>{t('back')}</Link>
      </nav>
      <div>
        <h1 className="text-2xl font-semibold">{t('detail.title')}: {action}</h1>
        <p className="mt-1 text-xs text-muted"><code>{ev.entity_type}</code></p>
      </div>
      <dl className="card grid gap-3 p-4 au-dl">
        {row(t('detail.when'), <time dateTime={ev.at}>{fmt.format(new Date(ev.at))}</time>)}
        {row(t('detail.who'), who)}
        {row(t('detail.roles'), ev.actor_role_keys?.length ? ev.actor_role_keys.join(', ') : '—')}
        {row(t('detail.action'), <><span>{action}</span> <code className="text-xs text-muted">{ev.action}</code></>)}
        {row(t('detail.what'), <code>{ev.entity_type}</code>)}
        {row(t('detail.record'), ev.entity_id ? <code className="au-id">{ev.entity_id}</code> : '—')}
        {row(t('detail.district'), ev.district_code ?? t('platform'))}
        {ev.request_id ? row(t('detail.request'), <code>{ev.request_id}</code>) : null}
      </dl>
      {record ? <Link href={record} className="btn btn-ghost btn-sm w-fit" data-testid="audit-record-link">{t('openRecord')}</Link> : null}
      <section className="card grid gap-3 p-4" aria-labelledby="au-changes">
        <h2 id="au-changes" className="font-semibold">{t('diff.caption')}</h2>
        <DiffTable action={ev.action} before={ev.before} after={ev.after} label={t('diff.caption')} />
      </section>
    </div>
  );
}
