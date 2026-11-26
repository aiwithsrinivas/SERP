import type { InvitationPreview } from '@serp/db';

/**
 * The seam between the portal and an identity provider (ADR-22). Two implementations:
 *   * Supabase Auth via @supabase/ssr cookie sessions (`./supabase/provider.ts`) — the real path;
 *   * the local stand-in (`@serp/local-stack`) — development and tests on this machine only.
 * Data never flows through this interface: data goes through the portal RPC functions (`@serp/db` portalRpc).
 */

export type Aal = 'aal1' | 'aal2';

export interface AuthSession {
  userId: string;
  email: string | null;
  aal: Aal;
}

export type SignInResult =
  | { ok: true; userId: string }
  | { ok: false; reason: 'invalid' }
  | { ok: false; reason: 'locked'; retryAfterSeconds: number | null }
  | { ok: false; reason: 'unavailable' };

export interface Assurance {
  current: Aal;
  /** aal2 when the user has a verified factor (Supabase getAuthenticatorAssuranceLevel nextLevel). */
  next: Aal;
  verifiedFactors: number;
}

export interface TotpEnrolment {
  factorId: string;
  /** QR code as an image URL (data: URI) — rendered with <img>. */
  qrImageUrl: string;
  /** Base32 secret for manual entry. */
  secret: string;
  /** otpauth:// URI */
  uri: string;
}

export type VerifyResult = { ok: true } | { ok: false; reason: 'invalid' | 'no_factor' | 'unavailable' };

export type ResetResult = { ok: true } | { ok: false; reason: 'invalid' | 'expired' | 'weak' | 'unavailable' };

export interface AuthProvider {
  readonly mode: 'supabase' | 'local';
  getSession(): Promise<AuthSession | null>;
  signInWithPassword(email: string, password: string): Promise<SignInResult>;
  signOut(): Promise<void>;
  getAssurance(): Promise<Assurance>;
  /** Starts TOTP enrolment (an unverified factor). */
  enrollTotp(): Promise<TotpEnrolment>;
  /** Verifies a code: for `factorId` (enrolment) or, when null, against the user's verified factor (challenge). Success = aal2. */
  verifyTotp(factorId: string | null, code: string): Promise<VerifyResult>;
  /** Always resolves the same way whether or not the account exists (no account enumeration). */
  requestPasswordReset(email: string, redirectTo: string): Promise<void>;
  completePasswordReset(link: { token: string } | { code: string }, newPassword: string): Promise<ResetResult>;
}

export type AcceptResult =
  | { ok: true; email: string }
  | { ok: false; reason: 'not_found' | 'expired' | 'used' | 'account_exists' | 'not_authorised' | 'weak_password' | 'unavailable' };

export interface InvitationMessage {
  to: string;
  link: string;
  districtName: string;
  roleName: string;
  expiresAt: string;
}

/** Server-only invitation job: preview and accept (service role), and delivery of the link. */
export interface InvitationService {
  preview(token: string): Promise<InvitationPreview | null>;
  accept(token: string, input: { fullName: string; password: string }): Promise<AcceptResult>;
  deliver(message: InvitationMessage): Promise<{ delivered: boolean; channel: string }>;
}

export interface CookieOptions {
  httpOnly?: boolean;
  secure?: boolean;
  sameSite?: 'lax' | 'strict' | 'none';
  path?: string;
  maxAge?: number;
  expires?: Date;
}

/** Minimal cookie access so providers stay independent of Next.js (`next/headers` in the portal). */
export interface CookieJar {
  get(name: string): string | undefined;
  getAll(): { name: string; value: string }[];
  set(name: string, value: string, options?: CookieOptions): void;
  delete(name: string): void;
}
