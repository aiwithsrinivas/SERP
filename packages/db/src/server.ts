import 'server-only';

/**
 * Server-only entry. Importing this from a client component fails the build (`server-only`), and
 * apps/public-web is forbidden from importing it at all (ESLint no-restricted-imports + bundle scan).
 * The secret key is used only by server jobs (invitations, scheduled rollups, notifications;
 * SECURITY_DESIGN §2.4), never by request handlers acting for a user.
 */
export { parseServerEnv, serverEnvSchema } from './env';
export type { ServerEnv } from './env';
