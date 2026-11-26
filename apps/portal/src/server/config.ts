import 'server-only';

/**
 * Server configuration of the portal. SERP_AUTH_MODE selects the identity/data transport (ADR-22):
 *   supabase (default) — @supabase/ssr cookie sessions + supabase-js RPC; the real path.
 *   local              — the local stand-in (@serp/local-stack); development on this machine only.
 */
export type AuthMode = 'supabase' | 'local';

export function authMode(): AuthMode {
  return process.env.SERP_AUTH_MODE === 'local' ? 'local' : 'supabase';
}

/** HMAC secret for the idle-activity cookie (and the local session cookie). Never sent to the browser. */
export function sessionSecret(): string {
  const value = process.env.SERP_SESSION_SECRET;
  if (!value || value.length < 32) throw new Error('SERP_SESSION_SECRET (32+ characters) is not configured');
  return value;
}

/**
 * Origin used in links we send (invitations, password reset). Configured, never taken from the Host header
 * (host-header injection, SECURITY_DESIGN §5). Must be in Supabase Auth's redirect allow-list.
 */
export function portalOrigin(): string {
  const value = process.env.PORTAL_ORIGIN ?? 'http://localhost:3001';
  const url = new URL(value);
  return url.origin;
}

export function secureCookies(): boolean {
  return portalOrigin().startsWith('https://');
}

/**
 * Base URL of the public district sites (path mode, ADR-24: `{base}/{locale}/{district code}`). Configuration, never a
 * literal in screens: PUBLIC_SITE_BASE_URL, defaulting to the live vercel.app site (OPEN_DECISIONS #48).
 */
export function publicSiteBaseUrl(): string {
  const value = process.env.PUBLIC_SITE_BASE_URL?.trim() || 'https://serp-public-web.vercel.app';
  const url = new URL(value);
  if (url.protocol !== 'https:' && url.protocol !== 'http:') throw new Error('PUBLIC_SITE_BASE_URL must be an http(s) URL');
  return url.origin;
}
