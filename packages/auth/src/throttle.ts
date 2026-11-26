import { z } from 'zod';

/**
 * Back-off after failed sign-ins (SECURITY_DESIGN §3 "lockout with back-off"). The policy is configuration
 * (core.settings key auth.signin.backoff). Used by the local stand-in; on the real path Supabase Auth applies
 * its own per-IP rate limits ([auth.rate_limit] in supabase/config.toml).
 */
export const backoffPolicySchema = z.object({
  free_failures: z.number().int().min(1).max(50),
  base_seconds: z.number().int().min(1).max(3600),
  max_seconds: z.number().int().min(1).max(86_400),
  window_minutes: z.number().int().min(1).max(1440),
});
export type BackoffPolicy = z.infer<typeof backoffPolicySchema>;

export interface ThrottleState {
  failures: number;
  /** epoch ms of the first failure in the current window */
  windowStart: number;
  /** epoch ms until which sign-in is refused; 0 = not locked */
  lockedUntil: number;
}

/** Seconds to wait after `failures` consecutive failures: 0 up to the free allowance, then doubling to the cap. */
export function lockSeconds(failures: number, policy: BackoffPolicy): number {
  if (failures <= policy.free_failures) return 0;
  const exp = failures - policy.free_failures - 1;
  return Math.min(policy.max_seconds, policy.base_seconds * 2 ** Math.min(exp, 30));
}

/** Seconds the caller must still wait, or 0. */
export function retryAfterSeconds(state: ThrottleState | null, nowMs: number): number {
  if (!state || state.lockedUntil <= nowMs) return 0;
  return Math.ceil((state.lockedUntil - nowMs) / 1000);
}

/** State after a failed attempt (the window restarts once it has passed). */
export function recordFailure(state: ThrottleState | null, nowMs: number, policy: BackoffPolicy): ThrottleState {
  const fresh = !state || nowMs - state.windowStart > policy.window_minutes * 60_000;
  const failures = fresh ? 1 : state.failures + 1;
  const windowStart = fresh ? nowMs : state.windowStart;
  const lock = lockSeconds(failures, policy);
  return { failures, windowStart, lockedUntil: lock > 0 ? nowMs + lock * 1000 : 0 };
}
