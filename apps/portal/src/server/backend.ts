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

export const getBackend = cache(async (): Promise<Backend> => (authMode() === 'local' ? localBackend() : supabaseBackend()));
