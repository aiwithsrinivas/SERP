import type { MilestoneState, ReviewState } from '@serp/db/projects';
import { localName } from './names';

/**
 * Presentation rules of the project-spine screens (pure, unit-tested). Buttons follow PERMISSION CODES held in the district
 * (portal.my_context), never role names; hiding is not security: the database decides again on every step.
 */
export const PROJ_PERMISSIONS = {
  read: 'proj.project.read',
  create: 'proj.project.create',
  update: 'proj.project.update',
  unitRead: 'proj.unit.read',
  unitCreate: 'proj.unit.create',
  unitUpdate: 'proj.unit.update',
  eventCreate: 'proj.event.create',
  eventReview: 'proj.event.review',
} as const;

type Tone = 'ok' | 'warn' | 'bad' | 'info' | undefined;

/** Tone of a canonical status chip (text is always shown too: WCAG 1.4.1). Codes are the spine's fixed vocabulary. */
export function canonicalTone(code: string): Tone {
  if (code === 'grounded' || code === 'operating' || code === 'closed') return 'ok';
  if (code === 'on_hold') return 'warn';
  if (code === 'cancelled') return 'bad';
  return 'info';
}

export function milestoneTone(state: MilestoneState): Tone {
  if (state === 'reached') return 'ok';
  if (state === 'reached_late') return 'warn';
  if (state === 'overdue') return 'bad';
  return 'info';
}

export function reviewTone(state: ReviewState): Tone {
  if (state === 'accepted' || state === 'auto_accepted') return 'ok';
  if (state === 'pending') return 'warn';
  return 'bad';
}

/** A label from configuration (canonical status, reason, template text) in the interface language. */
export const labelOf = (locale: string, en: string | null | undefined, te: string | null | undefined) => localName(locale, en, te);

/** Can this user review this event? Needs the review code, a pending event and someone else's authorship. */
export function canReviewEvent(permissions: ReadonlySet<string>, e: { review_state: ReviewState; created_by_me: boolean }): boolean {
  return permissions.has(PROJ_PERMISSIONS.eventReview) && e.review_state === 'pending' && !e.created_by_me;
}

/** "PRJ-…" codes are shown as they are; a unit of an individual enterprise has no label, only its code. */
export function unitTitle(u: { code: string; label: string | null }): string {
  return u.label ? `${u.label} · ${u.code}` : u.code;
}

/** Share of reached as a whole percentage (0..100), or null when nothing to measure. */
export function share(part: number, whole: number): number | null {
  if (!whole) return null;
  return Math.min(100, Math.round((part / whole) * 100));
}

/** Search text match on any of the values (case-insensitive). */
export function matchesText(query: string, ...values: (string | null | undefined)[]): boolean {
  const q = query.trim().toLowerCase();
  if (!q) return true;
  return values.some((v) => (v ?? '').toLowerCase().includes(q));
}
