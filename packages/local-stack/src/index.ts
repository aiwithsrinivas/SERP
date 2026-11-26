import 'server-only';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { PGlite } from '@electric-sql/pglite';
import type { CookieJar, InvitationService } from '@serp/auth';
import type { PortalRpcArgs, PortalUserRpcName } from '@serp/db';
import { LocalAuthProvider } from './auth-provider';
import { callRpc, findRepoRoot, openDatabase, resolveDataDir, withClaims } from './database';
import { seedDemoUsers } from './demo-users';
import { assertLocalStandInAllowed, banner } from './guard';
import { createLocalInvitationService } from './invitations';

/**
 * LOCAL DEVELOPMENT ONLY (ADR-22). One in-process stack per Node process (kept on globalThis so Next.js dev
 * reloads reuse it): file-backed PGlite with the real migrations and seeds, the local auth stand-in and the
 * local invitation job. `getLocalStack()` refuses to start outside local development (guard.ts).
 *
 * Production builds of the portal never contain this package: next.config.ts aliases it to a stub that throws,
 * and `pnpm bundle-scan` fails if the stand-in marker appears in the build output.
 */

export { LOCAL_SESSION_COOKIE } from './auth-provider';
export { assertLocalStandInAllowed, LOCAL_STAND_IN_MARKER, LocalStandInRefused, localStandInRefusals } from './guard';
export { readOutbox } from './mail';

/** Bump when demo-user or local-auth seeding changes (forces a local rebuild). */
const STACK_VERSION = 'local-stack-1';

export interface LocalStack {
  readonly root: string;
  readonly dataDir: string;
  readonly db: PGlite;
  readonly sessionSecret: string;
  readonly invitations: InvitationService;
  auth(jar: CookieJar): LocalAuthProvider;
  /** Calls a portal RPC function as the signed-in user of `auth` (RLS applies). */
  rpc<N extends PortalUserRpcName>(auth: LocalAuthProvider, name: N, args: PortalRpcArgs<N>): Promise<unknown>;
}

interface Holder {
  promise?: Promise<LocalStack>;
}
const holder = globalThis as unknown as { __serpLocalStack?: Holder };

function sessionSecret(root: string): string {
  const fromEnv = process.env.SERP_SESSION_SECRET;
  if (fromEnv && fromEnv.length >= 32) return fromEnv;
  const file = join(root, '.local', 'session-secret');
  if (existsSync(file)) return readFileSync(file, 'utf8').trim();
  throw new Error('local stand-in: SERP_SESSION_SECRET is not set; start the portal with `pnpm dev:local`');
}

async function start(): Promise<LocalStack> {
  assertLocalStandInAllowed(process.env);
  const root = findRepoRoot();
  const dataDir = resolveDataDir(root);
  // SERP_LOCAL_RESET_TOKEN (set once by scripts/dev-local.mjs) or SERP_LOCAL_RESET=1 (single-process tests).
  const resetToken = process.env.SERP_LOCAL_RESET_TOKEN ?? (process.env.SERP_LOCAL_RESET === '1' ? `reset-${process.pid}-${Date.now()}` : null);
  const { db, created } = await openDatabase(root, dataDir, STACK_VERSION, resetToken);
  if (created) await seedDemoUsers(db, dataDir);
  const secret = sessionSecret(root);
  console.warn(banner(dataDir));

  const invitations = createLocalInvitationService(db, dataDir);
  return {
    root,
    dataDir,
    db,
    sessionSecret: secret,
    invitations,
    auth: (jar) => new LocalAuthProvider({ db, dataDir, sessionSecret: secret, jar }),
    async rpc(auth, name, args) {
      const claims = await auth.claims();
      if (!claims) throw new Error('not signed in');
      return withClaims(db, claims, (tx) => callRpc(tx, name, args));
    },
  };
}

export function getLocalStack(): Promise<LocalStack> {
  holder.__serpLocalStack ??= {};
  const h = holder.__serpLocalStack;
  h.promise ??= start().catch((error: unknown) => {
    h.promise = undefined;
    throw error;
  });
  return h.promise;
}

