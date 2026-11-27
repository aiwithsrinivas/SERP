import 'server-only';
import { cache } from 'react';
import type { AuthProvider, InvitationService, UserAdminService } from '@serp/auth';
import { SupabaseAuthProvider } from '@serp/auth/supabase';
import { createSupabaseInvitationService } from '@serp/auth/supabase/invite-job';
import { createSupabaseUserAdminService } from '@serp/auth/supabase/user-admin-job';
import { PORTAL_SCHEMA, RpcError, assertRpcArgs, type PortalRpcArgs, type PortalUserRpcName } from '@serp/db';
import { getLocalStack } from '@serp/local-stack';
import { authMode } from './config';
import { cookieJar } from './cookies';
import { adminClient, userClient } from './supabase';

/**
 * One backend per request: an AuthProvider and the portal RPC transport. The ONLY difference between the two
 * modes is transport (ADR-22): both call the same SQL functions in schema `portal` with the same identity.
 */
export interface Backend {
  readonly mode: 'supabase' | 'local';
  readonly auth: AuthProvider;
  rpc<N extends PortalUserRpcName>(name: N, args: PortalRpcArgs<N>): Promise<unknown>;
  invitations(): Promise<InvitationService>;
  /** Server-only user administration (Add user, temporary passwords): runs only after a portal.* function decided. */
  userAdmin(): Promise<UserAdminService>;
}

async function supabaseBackend(): Promise<Backend> {
  const client = userClient(await cookieJar());
  return {
    mode: 'supabase',
    auth: new SupabaseAuthProvider(client),
    async rpc(name, args) {
      assertRpcArgs(name, args as Record<string, unknown>);
      const { data, error } = await client.schema(PORTAL_SCHEMA).rpc(name, args);
      if (error) throw new RpcError(error.code ?? 'XX000', error.message);
      return data;
    },
    invitations: async () => createSupabaseInvitationService(adminClient()),
    userAdmin: async () => createSupabaseUserAdminService(adminClient()),
  };
}

async function localBackend(): Promise<Backend> {
  const stack = await getLocalStack();
  const auth = stack.auth(await cookieJar());
  return {
    mode: 'local',
    auth,
    rpc: (name, args) => stack.rpc(auth, name, args),
    invitations: async () => stack.invitations,
    userAdmin: async () => stack.userAdmin,
  };
}

/**
 * Optional RPC timing (SERP_RPC_TIMING=1, server log only; never on by default): one line per call with its start
 * offset from the request's first call and its duration, so sequential rounds ("waterfalls") are visible. No argument
 * values are logged (they can carry personal data).
 */
function timed(be: Backend): Backend {
  if (process.env.SERP_RPC_TIMING !== '1') return be;
  const id = Math.random().toString(36).slice(2, 8);
  let first: number | null = null;
  return {
    ...be,
    async rpc(name, args) {
      const start = performance.now();
      first ??= start;
      try {
        return await be.rpc(name, args);
      } finally {
        const end = performance.now();
        console.log(`[rpc] ${id} +${(start - first).toFixed(1)}ms ${name} ${(end - start).toFixed(1)}ms`);
      }
    },
  };
}

export const getBackend = cache(async (): Promise<Backend> => timed(authMode() === 'local' ? await localBackend() : await supabaseBackend()));
