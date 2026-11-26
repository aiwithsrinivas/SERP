import type { ReactNode } from 'react';

/** Inline message. Errors are announced (role=alert); confirmations politely (role=status). */
export function Notice({ tone, children }: { tone: 'info' | 'ok' | 'error' | 'warn'; children: ReactNode }) {
  const colour = tone === 'error' ? 'var(--serp-danger)' : tone === 'ok' ? 'var(--serp-success)' : tone === 'warn' ? 'var(--serp-warning)' : 'var(--serp-info)';
  return (
    <div role={tone === 'error' ? 'alert' : 'status'} className="rounded-[var(--radius-control)] border px-3 py-2 text-sm"
      style={{ borderColor: `color-mix(in srgb, ${colour} 45%, transparent)`, background: `color-mix(in srgb, ${colour} 10%, transparent)` }}>
      {children}
    </div>
  );
}
