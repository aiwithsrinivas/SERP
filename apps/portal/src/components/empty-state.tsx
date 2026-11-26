import type { ReactNode } from 'react';

export function EmptyState({ title, children }: { title: string; children?: ReactNode }) {
  return (
    <div className="empty" role="status">
      <h2 className="text-base font-semibold text-fg">{title}</h2>
      {children ? <div className="max-w-prose text-sm">{children}</div> : null}
    </div>
  );
}
