'use client';

import { useActionState, useId } from 'react';
import { useFormStatus } from 'react-dom';
import { useTranslations } from 'next-intl';
import type { ContentStatus, WebsiteItemType, WorkflowAction } from '@serp/db/website';
import { Notice } from '@/components/notice';
import { transitionAction, type WebsiteFormState } from '@/app/actions/website';
import { openActions, type WorkflowCan } from '@/lib/website-view';

const LABEL: Record<WorkflowAction, string> = {
  submit: 'submit', approve: 'approve', send_back: 'sendBack', publish: 'publish', withdraw: 'withdraw',
};

function Pending({ children, className }: { children: string; className: string }) {
  const { pending } = useFormStatus();
  return <button type="submit" className={className} disabled={pending} aria-busy={pending}>{children}</button>;
}

function ActionForm({ district, itemType, id, title, action, back, compact }: {
  district: string; itemType: WebsiteItemType; id: string; title: string; action: WorkflowAction; back: string; compact: boolean;
}) {
  const t = useTranslations();
  const [state, run] = useActionState<WebsiteFormState, FormData>(transitionAction, {});
  const noteId = useId();
  const needsNote = action === 'send_back' || action === 'withdraw';
  const label = t(`website.workflow.${LABEL[action]}`);
  const size = compact ? ' btn-sm' : '';
  const hidden = (
    <>
      <input type="hidden" name="district" value={district} />
      <input type="hidden" name="itemType" value={itemType} />
      <input type="hidden" name="id" value={id} />
      <input type="hidden" name="action" value={action} />
      <input type="hidden" name="back" value={back} />
    </>
  );
  const error = state.error ? <Notice tone="error">{t(state.error)}</Notice> : null;
  if (!needsNote) {
    return (
      <form action={run} className="grid gap-2">
        {hidden}
        <Pending className={`btn ${action === 'approve' || action === 'publish' || action === 'submit' ? 'btn-primary' : 'btn-ghost'}${size}`}>{label}</Pending>
        {error}
      </form>
    );
  }
  return (
    <details className="inline-form" open={Boolean(state.error)}>
      <summary className={`btn ${action === 'withdraw' ? 'btn-danger' : 'btn-ghost'}${size}`}
        aria-label={compact ? t('website.workflow.itemLabel', { action: label, title }) : undefined}>{label}</summary>
      <form action={run} className="mt-2 grid gap-2">
        {hidden}
        <label htmlFor={noteId} className="text-sm font-medium">
          {t(action === 'withdraw' ? 'website.workflow.reason' : 'website.workflow.note')}
        </label>
        <textarea id={noteId} name="note" className="input" rows={3} maxLength={500} required
          aria-invalid={state.fields?.note ? true : undefined} />
        {state.fields?.note ? <p className="field-error">{t(state.fields.note)}</p> : null}
        <Pending className={`btn ${action === 'withdraw' ? 'btn-danger' : 'btn-ghost'}${size} w-fit`}>
          {t(action === 'withdraw' ? 'website.workflow.confirmWithdraw' : 'website.workflow.confirmSendBack')}
        </Pending>
        {error}
      </form>
    </details>
  );
}

/**
 * The workflow buttons of one item: Send for review · Approve · Publish · Send back (note) · Withdraw (reason). Only the
 * steps the user's permissions open are shown; the database checks the permission and the current status again and a
 * refusal is shown as a plain message.
 */
export function WorkflowBar({ district, itemType, id, title, status, can, back, compact = false }: {
  district: string; itemType: WebsiteItemType; id: string; title: string; status: ContentStatus; can: WorkflowCan; back: string; compact?: boolean;
}) {
  const t = useTranslations('website.workflow');
  const actions = openActions(status, can);
  if (actions.length === 0) return compact ? null : <p className="text-sm text-muted">{t('none')}</p>;
  return (
    <div className={`flex flex-wrap items-start gap-2${compact ? '' : ' gap-3'}`} data-testid="workflow-bar">
      {actions.map((a) => <ActionForm key={a} district={district} itemType={itemType} id={id} title={title} action={a} back={back} compact={compact} />)}
    </div>
  );
}
