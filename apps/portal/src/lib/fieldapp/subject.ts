/** One thing the phone may record an update for (a project, or a unit such as an entrepreneur), from the user's own working set. */
export interface Subject {
  /** Stable key: project id or unit id. */
  key: string;
  projectId: string;
  unitId: string | null;
  title: string;
  subtitle: string;
  place: string;
  stage: string;
  /** The next stage a status change may move to (no reason needed), when there is one. */
  next: { code: string; name: string } | null;
  pending: number;
}
