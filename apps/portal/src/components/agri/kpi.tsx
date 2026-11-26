import type { ReactNode } from 'react';

/** One headline figure: label, value and an optional line under it (compact on phones). */
export function Kpi({ label, value, sub, testId }: { label: string; value: ReactNode; sub?: ReactNode; testId?: string }) {
  return (
    <div className="card kpi" data-testid={testId}>
      <p className="kpi-label">{label}</p>
      <p className="kpi-value tabular">{value}</p>
      {sub ? <p className="kpi-sub">{sub}</p> : null}
    </div>
  );
}
