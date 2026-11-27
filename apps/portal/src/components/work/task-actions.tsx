'use client';

import { useActionState, useId } from 'react';
import { useFormStatus } from 'react-dom';
import { useTranslations } from 'next-intl';
import { Notice } from '@/components/notice';
import {
  acknowledgeAction, addWatcherAction, assignAction, nudgeAction, removeWatcherAction, setStatusAction, toggleTemplateAction,
  type WorkFormState,
} from '@/app/actions/work';

function Pending({ children, className, label }: { children: string; className: string; label?: string }) {
  const { pending } = useFormStatus();
  return <button type="submit" className={className} disabled={pending} aria-busy={pending} aria-label={label}>{children}</button>;
}

function Refusal({ state }: { state: WorkFormState }) {
  const t = useTranslations();
  return state.error ? <Notice tone="error">{t(state.error)}</Notice> : null;
}

function FieldError({ state, name }: { state: WorkFormState; name: string }) {
  const t = useTranslations();
  const key = state.fields?.[name];
  return key ? <p className="field-error">{t(key)}</p> : null;
}

/**
 * Status moves of a task from its record: Start, Blocked (reason), Done (optional note), Cancel (supervisors, note). The
 * buttons shown come from the row's can_* columns (the database computed them); the guard decides again.
 */
export function StatusActions({ district, id, rowVersion, status, canDone, canCancel, title }: {
  district: string; id: string; rowVersion: number; status: string; canDone: boolean; canCancel: boolean; title: string;
}) {
  const t = useTranslations('tasks.actions');
  const [state, run] = useActionState<WorkFormState, FormData>(setStatusAction, {});
  const ids = { block: useId(), done: useId(), cancel: useId() };
  const hidden = (s: string) => (
    <>
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="id" value={id} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      <input type="hidden" name="status" value={s} />
    </>
  );
  return (
    <div className="grid gap-3" data-testid="task-status-actions">
      <div className="row-actions">
        {status === 'open' || status === 'blocked' ? (
          <form action={run}>{hidden('in_progress')}<Pending className="btn btn-primary btn-sm" label={status === 'blocked' ? t('resumeOf', { title }) : t('startOf', { title })}>{status === 'blocked' ? t('resume') : t('start')}</Pending></form>
        ) : null}
        {status !== 'blocked' ? (
          <details className="inline-form" open={Boolean(state.fields?.blockedReason)}>
            <summary className="btn btn-ghost btn-sm">{t('block')}</summary>
            <form action={run} className="mt-2 grid gap-2" noValidate>
              {hidden('blocked')}
              <label htmlFor={ids.block} className="text-sm font-medium">{t('blockedReason')}</label>
              <textarea id={ids.block} name="blockedReason" className="input" rows={2} maxLength={1000} required
                aria-invalid={state.fields?.blockedReason ? true : undefined} />
              <FieldError state={state} name="blockedReason" />
              <Pending className="btn btn-primary btn-sm w-fit">{t('confirmBlock')}</Pending>
            </form>
          </details>
        ) : null}
        {canDone ? (
          <details className="inline-form">
            <summary className="btn btn-ghost btn-sm" data-testid="task-done-open">{t('done')}</summary>
            <form action={run} className="mt-2 grid gap-2" noValidate>
              {hidden('done')}
              <label htmlFor={ids.done} className="text-sm font-medium">{t('note')}</label>
              <textarea id={ids.done} name="note" className="input" rows={2} maxLength={1000} />
              <Pending className="btn btn-primary btn-sm w-fit">{t('confirmDone')}</Pending>
            </form>
          </details>
        ) : null}
        {canCancel ? (
          <details className="inline-form" open={Boolean(state.fields?.note)}>
            <summary className="btn btn-ghost btn-sm">{t('cancel')}</summary>
            <form action={run} className="mt-2 grid gap-2" noValidate>
              {hidden('cancelled')}
              <label htmlFor={ids.cancel} className="text-sm font-medium">{t('cancelNote')}</label>
              <textarea id={ids.cancel} name="note" className="input" rows={2} maxLength={1000} required aria-invalid={state.fields?.note ? true : undefined} />
              <FieldError state={state} name="note" />
              <Pending className="btn btn-danger btn-sm w-fit">{t('confirmCancel')}</Pending>
            </form>
          </details>
        ) : null}
      </div>
      {state.error && !state.fields ? <Refusal state={state} /> : null}
    </div>
  );
}

/** Give the task to another person (work.task.assign). */
export function AssignForm({ district, id, rowVersion, people, current }: {
  district: string; id: string; rowVersion: number; people: { value: string; label: string }[]; current: string | null;
}) {
  const t = useTranslations('tasks.actions');
  const [state, run] = useActionState<WorkFormState, FormData>(assignAction, {});
  const sel = useId();
  return (
    <form action={run} className="grid gap-2" data-testid="task-assign">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="id" value={id} />
      <input type="hidden" name="rowVersion" value={String(rowVersion)} />
      <label htmlFor={sel} className="text-sm font-medium">{t('assignTo')}</label>
      <select id={sel} name="ownerUserId" className="input" defaultValue={current ?? ''} required>
        <option value="">—</option>
        {people.map((p) => <option key={p.value} value={p.value}>{p.label}</option>)}
      </select>
      <FieldError state={state} name="ownerUserId" />
      <Pending className="btn btn-ghost btn-sm w-fit">{t('assign')}</Pending>
      {state.error && !state.fields ? <Refusal state={state} /> : null}
    </form>
  );
}

/** Add a watcher (work.task.update). */
export function WatcherForm({ district, taskId, people }: { district: string; taskId: string; people: { value: string; label: string }[] }) {
  const t = useTranslations('tasks.watchers');
  const [state, run] = useActionState<WorkFormState, FormData>(addWatcherAction, {});
  const sel = useId();
  const note = useId();
  return (
    <details className="inline-form" open={Boolean(state.error)}>
      <summary className="btn btn-ghost btn-sm">{t('add')}</summary>
      <form action={run} className="mt-2 grid gap-2" noValidate>
        <input type="hidden" name="district" value={district} />
        <input type="hidden" name="taskId" value={taskId} />
        <label htmlFor={sel} className="text-sm font-medium">{t('person')}</label>
        <select id={sel} name="userId" className="input" defaultValue="" required>
          <option value="">—</option>
          {people.map((p) => <option key={p.value} value={p.value}>{p.label}</option>)}
        </select>
        <FieldError state={state} name="userId" />
        <label htmlFor={note} className="text-sm font-medium">{t('why')}</label>
        <input id={note} name="note" className="input" maxLength={300} />
        <Pending className="btn btn-primary btn-sm w-fit">{t('save')}</Pending>
        {state.error && !state.fields ? <Refusal state={state} /> : null}
      </form>
    </details>
  );
}

export function RemoveWatcherButton({ district, taskId, id, name }: { district: string; taskId: string; id: string; name: string }) {
  const t = useTranslations('tasks.watchers');
  const [state, run] = useActionState<WorkFormState, FormData>(removeWatcherAction, {});
  return (
    <form action={run}>
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="taskId" value={taskId} />
      <input type="hidden" name="id" value={id} />
      <Pending className="btn btn-ghost btn-sm" label={t('removeOf', { name })}>{t('remove')}</Pending>
      <Refusal state={state} />
    </form>
  );
}

/** Remind owner / Escalate now (CORE_FOUNDATION §14.7.1 "Manual actions"), each with an optional message. */
export function NudgeForm({ district, taskId, kind }: { district: string; taskId: string; kind: 'remind' | 'escalate' }) {
  const t = useTranslations('tasks.actions');
  const [state, run] = useActionState<WorkFormState, FormData>(nudgeAction, {});
  const note = useId();
  return (
    <details className="inline-form" open={Boolean(state.error)}>
      <summary className="btn btn-ghost btn-sm" data-testid={`task-${kind}-open`}>{kind === 'remind' ? t('remind') : t('escalate')}</summary>
      <form action={run} className="mt-2 grid gap-2" noValidate>
        <input type="hidden" name="district" value={district} />
        <input type="hidden" name="taskId" value={taskId} />
        <input type="hidden" name="kind" value={kind} />
        <p className="text-xs text-muted">{kind === 'remind' ? t('remindHint') : t('escalateHint')}</p>
        <label htmlFor={note} className="text-sm font-medium">{t('message')}</label>
        <textarea id={note} name="note" className="input" rows={2} maxLength={500} />
        <Pending className="btn btn-primary btn-sm w-fit">{kind === 'remind' ? t('confirmRemind') : t('confirmEscalate')}</Pending>
        <Refusal state={state} />
      </form>
    </details>
  );
}

/** Acknowledge an escalation (only the person it went to; the database decides). */
export function AcknowledgeForm({ district, escalationId, back, title }: { district: string; escalationId: string; back: string; title: string }) {
  const t = useTranslations('tasks.actions');
  const [state, run] = useActionState<WorkFormState, FormData>(acknowledgeAction, {});
  const note = useId();
  return (
    <details className="inline-form" open={Boolean(state.error)}>
      <summary className="btn btn-primary btn-sm" aria-label={t('acknowledgeOf', { title })}>{t('acknowledge')}</summary>
      <form action={run} className="mt-2 grid gap-2" noValidate>
        <input type="hidden" name="district" value={district} />
        <input type="hidden" name="escalationId" value={escalationId} />
        <input type="hidden" name="back" value={back} />
        <label htmlFor={note} className="text-sm font-medium">{t('ackNote')}</label>
        <textarea id={note} name="note" className="input" rows={2} maxLength={500} />
        <Pending className="btn btn-primary btn-sm w-fit">{t('confirmAcknowledge')}</Pending>
        <Refusal state={state} />
      </form>
    </details>
  );
}

/** Switch a district template on or off. */
export function TemplateToggle({ district, id, enabled }: { district: string; id: string; enabled: boolean }) {
  const t = useTranslations('tasks.templates');
  const [state, run] = useActionState<WorkFormState, FormData>(toggleTemplateAction, {});
  return (
    <form action={run} className="grid gap-2">
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="id" value={id} />
      <input type="hidden" name="enabled" value={enabled ? 'false' : 'true'} />
      <Pending className={enabled ? 'btn btn-ghost btn-sm w-fit' : 'btn btn-primary btn-sm w-fit'}>{enabled ? t('disable') : t('enable')}</Pending>
      <Refusal state={state} />
    </form>
  );
}
