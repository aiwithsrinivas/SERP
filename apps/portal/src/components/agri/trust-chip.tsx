import type { TrustLevel } from '@serp/db/chc';
import { trustTone } from '@/lib/agri-view';

/** Trust ladder chip (ADR-08): text, not colour alone (WCAG 1.4.1). */
export function TrustChip({ level, label }: { level: TrustLevel; label: string }) {
  return <span className="pill" data-tone={trustTone(level)} data-trust={level}>{label}</span>;
}
