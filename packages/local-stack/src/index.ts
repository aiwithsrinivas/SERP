import 'server-only';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { PGlite } from '@electric-sql/pglite';
import type { CookieJar, InvitationService, UserAdminService } from '@serp/auth';
import type { PortalRpcArgs, PortalServiceRpcName, PortalUserRpcName, PublicSiteRpcArgs, PublicSiteRpcName } from '@serp/db';
import { LocalAuthProvider } from './auth-provider';
import { callRpc, findRepoRoot, openDatabase, resolveDataDir, withClaims } from './database';
import { seedDemoUsers } from './demo-users';
import { assertLocalStandInAllowed, banner } from './guard';
import { createLocalInvitationService } from './invitations';
import { createLocalUserAdminService } from './user-admin';
import { seedLocalBuyerLots } from './buyer-lots';
import { loadLocalDemoPack } from './demo-pack';
import { callPublicSiteRpc, seedLocalPublicSite } from './public-site';
import { seedLocalProducts } from './products';
import { createLocalFileStore, type StoredObject } from './file-store';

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
export { LOCAL_DRAFT_SLUG, LOCAL_DRAFT_TITLE, LOCAL_HOST_SUFFIX } from './public-site';
export { LocalStorageRefused, type StoredObject } from './file-store';

/** Bump when demo-user or local-auth seeding changes (forces a local rebuild). */
const STACK_VERSION = 'local-stack-3';

export interface LocalStack {
  readonly root: string;
  readonly dataDir: string;
  readonly db: PGlite;
  readonly sessionSecret: string;
  readonly invitations: InvitationService;
  /** Add user, temporary passwords, end of the forced change (stand-in for the server-only Supabase job). */
  readonly userAdmin: UserAdminService;
  auth(jar: CookieJar): LocalAuthProvider;
  /** Calls a portal RPC function as the signed-in user of `auth` (RLS applies). */
  rpc<N extends PortalUserRpcName>(auth: LocalAuthProvider, name: N, args: PortalRpcArgs<N>): Promise<unknown>;
  /** Calls a public_site function as role anon with no session, exactly like the publishable key (ADR-24). */
  publicRpc<N extends PublicSiteRpcName>(name: N, args: PublicSiteRpcArgs<N>): Promise<unknown>;
  /** Stand-in for Supabase Storage: upload (insert only) as the signed-in user; the same SQL storage rule decides. */
  uploadFile(auth: LocalAuthProvider, bucket: string, path: string, bytes: Uint8Array): Promise<void>;
  /** Download as the signed-in user; null when the storage rule refuses or the object is missing. */
  downloadFile(auth: LocalAuthProvider, bucket: string, path: string): Promise<StoredObject | null>;
  /** Calls a service-only portal function as service_role, like a server job with the secret key (e.g. the task job). */
  serviceRpc<N extends PortalServiceRpcName>(name: N, args: PortalRpcArgs<N>): Promise<unknown>;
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
  if (created) {
    await seedDemoUsers(db, dataDir);
    await seedLocalPublicSite(db);
    // LOCAL ONLY sample buyer lots, on request (the public e2e run): never real data (ADR-19 tests).
    if (process.env.SERP_LOCAL_SAMPLE_LOTS === '1') await seedLocalBuyerLots(db);
    // LOCAL ONLY sample products, on request (the public e2e run): never real data (DATABASE_DESIGN §10.3 tests).
    if (process.env.SERP_LOCAL_SAMPLE_PRODUCTS === '1') await seedLocalProducts(db);
    // LOCAL ONLY removable demo data pack, on request (screenshots, showcases): tools/demo-data, labelled sample data.
    if (process.env.SERP_LOCAL_DEMO === '1') await loadLocalDemoPack(db, root);
  }
  const secret = sessionSecret(root);
  console.warn(banner(dataDir));

  const invitations = createLocalInvitationService(db, dataDir);
  const files = createLocalFileStore(db, dataDir);
  const claimsOf = async (auth: LocalAuthProvider) => {
    const claims = await auth.claims();
    if (!claims) throw new Error('not signed in');
    return claims;
  };
  return {
    root,
    dataDir,
    db,
    sessionSecret: secret,
    invitations,
    userAdmin: createLocalUserAdminService(db),
    auth: (jar) => new LocalAuthProvider({ db, dataDir, sessionSecret: secret, jar }),
    async rpc(auth, name, args) {
      const claims = await auth.claims();
      if (!claims) throw new Error('not signed in');
      return withClaims(db, claims, (tx) => callRpc(tx, name, args));
    },
    publicRpc: (name, args) => withClaims(db, { role: 'anon' }, (tx) => callPublicSiteRpc(tx, name, args)),
    uploadFile: async (auth, bucket, path, bytes) => files.upload(await claimsOf(auth), bucket, path, bytes),
    downloadFile: async (auth, bucket, path) => files.download(await claimsOf(auth), bucket, path),
    serviceRpc: (name, args) => withClaims(db, { role: 'service_role' }, (tx) => callRpc(tx, name, args)),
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

