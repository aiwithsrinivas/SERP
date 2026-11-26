import type { ReactNode } from 'react';

/**
 * A table that may scroll sideways on phones. The wrapper is a labelled, focusable region so keyboard users can scroll
 * it even when the table holds no link or button (WCAG 2.1.1; axe scrollable-region-focusable).
 */
export function ScrollRegion({ label, card = true, children }: { label: string; card?: boolean; children: ReactNode }) {
  return (
    <div className={card ? 'card table-wrap' : 'table-wrap'} tabIndex={0} role="region" aria-label={label}>
      {children}
    </div>
  );
}
