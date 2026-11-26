import type { ContentStatus } from '@serp/db/website';

const TONE: Record<ContentStatus, string | undefined> = {
  draft: undefined, in_review: 'warn', approved: 'info', published: 'ok', withdrawn: 'bad',
};

/** Workflow status chip (text, not colour alone: WCAG 1.4.1). */
export function StatusChip({ status, label }: { status: ContentStatus; label: string }) {
  return <span className="pill" data-tone={TONE[status]} data-status={status}>{label}</span>;
}
