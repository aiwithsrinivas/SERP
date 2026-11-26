/**
 * Status, trust and completeness indicators of the Institution Registry. Text is always present (never colour alone,
 * WCAG 1.4.1); the tone only reinforces it.
 */
export function StatusPill({ status, label }: { status: string; label: string }) {
  const tone = status === 'active' ? 'ok' : status === 'dormant' ? 'warn' : status === 'dissolved' ? 'bad' : undefined;
  return <span className="pill" data-tone={tone} data-status={status}>{label}</span>;
}

export function TrustPill({ level, label }: { level: string; label: string }) {
  return <span className="pill" data-tone={level === 'verified' ? 'ok' : 'info'} data-trust={level}>{label}</span>;
}

/** Completeness as a thin bar with its percentage; `label` is the accessible name ("Profile 60% complete"). */
export function CompletenessBar({ pct, tone, label }: { pct: number; tone: 'ok' | 'warn' | 'bad'; label: string }) {
  const value = Math.max(0, Math.min(100, Math.round(pct)));
  return (
    <span className="meter" title={label}>
      <span className="meter-track" role="img" aria-label={label}>
        <span className="meter-fill" data-tone={tone} style={{ width: `${value}%` }} />
      </span>
      <span className="tabular text-xs text-muted" aria-hidden="true">{value}%</span>
    </span>
  );
}

/** Completeness ring for a record header. */
export function CompletenessRing({ pct, label }: { pct: number; label: string }) {
  const value = Math.max(0, Math.min(100, Math.round(pct)));
  return (
    <span className="ring" style={{ ['--p' as string]: value }} role="img" aria-label={label} title={label}>
      <b className="tabular" aria-hidden="true">{value}%</b>
    </span>
  );
}
