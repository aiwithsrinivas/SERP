import { z } from 'zod';

/**
 * Invitation link tokens (SECURITY_DESIGN §3, DATABASE_DESIGN §3.3). 32 random bytes, base64url (43 chars).
 * Only the SHA-256 hex digest reaches the database; the token itself lives only in the link.
 * WebCrypto keeps this usable in Node and edge runtimes alike.
 */
export const INVITE_TOKEN_BYTES = 32;
export const inviteTokenSchema = z.string().regex(/^[A-Za-z0-9_-]{43}$/, 'invite_link_invalid');

function base64url(bytes: Uint8Array): string {
  let binary = '';
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export function generateInviteToken(): string {
  const bytes = new Uint8Array(INVITE_TOKEN_BYTES);
  crypto.getRandomValues(bytes);
  return base64url(bytes);
}

/** Random URL-safe secret of n bytes (reset links, session ids in the local stand-in). */
export function randomToken(bytes = INVITE_TOKEN_BYTES): string {
  const buf = new Uint8Array(bytes);
  crypto.getRandomValues(buf);
  return base64url(buf);
}

export async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

/** Hash stored in iam.invitations.token_hash (matches encode(sha256(convert_to(token,'UTF8')),'hex')). */
export async function hashInviteToken(token: string): Promise<string> {
  inviteTokenSchema.parse(token);
  return sha256Hex(token);
}

export function isInvitationExpired(expiresAt: string | Date, now: Date = new Date()): boolean {
  const t = typeof expiresAt === 'string' ? Date.parse(expiresAt) : expiresAt.getTime();
  if (Number.isNaN(t)) return true;
  return t <= now.getTime();
}

/** Link sent to the invitee. The origin is the portal's own (allow-listed in supabase/config.toml redirects). */
export function invitationLink(origin: string, token: string): string {
  return `${origin.replace(/\/+$/, '')}/invite/${encodeURIComponent(token)}`;
}
