import Link from 'next/link';
import type { LinkedInstitution } from '@/lib/agri-view';

/**
 * The Institution Registry record a centre or cluster is linked to (DATABASE_DESIGN §4.5.1): its name (a link to the record
 * when the viewer may open it), type badge and status when not active; "outside your area" when the viewer cannot read
 * it (RLS returns only the id); "Not linked" otherwise. Server component; labels come from the caller (i18n).
 */
export function LinkedInstitutionView({ linked, href, typeLabel, statusLabel, labels, testId }: {
  linked: LinkedInstitution | null; href: string | null; typeLabel: string | null; statusLabel: string | null;
  labels: { notLinked: string; notVisible: string; openLabel: string }; testId: string;
}) {
  if (!linked) return <span data-testid={testId}>{labels.notLinked}</span>;
  if (!linked.visible || !linked.name) return <span data-testid={testId} className="text-muted">{labels.notVisible}</span>;
  return (
    <span data-testid={testId} data-institution={linked.id}>
      {href ? <Link href={href} className="link" aria-label={labels.openLabel}>{linked.name}</Link> : linked.name}
      {typeLabel ? <span className="pill ml-2 align-middle">{typeLabel}</span> : null}
      {linked.officialCode ? <span className="ml-2 text-xs text-muted">{linked.officialCode}</span> : null}
      {statusLabel && linked.status !== 'active' ? <span className="ml-2 text-xs text-muted">({statusLabel})</span> : null}
    </span>
  );
}
