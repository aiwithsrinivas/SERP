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
  /** Private Storage as the signed-in user (field evidence): storage policies (Supabase) or the same SQL rule (stand-in) decide. */
  readonly files: FileStore;
}

/** A stored object to hand to the browser: a short-lived signed URL (Supabase) or the bytes (stand-in). */
export type OpenedFile = { kind: 'redirect'; url: string } | { kind: 'bytes'; bytes: Uint8Array; contentType: string };

export interface FileStore {
  /** Insert only (never overwrites). Throws when the storage rule refuses. */
  upload(bucket: string, path: string, bytes: Uint8Array, contentType: string): Promise<void>;
  /** Null when the storage rule refuses or the object is missing. Signed URLs live 5 minutes (SECURITY_DESIGN §4). */
  open(bucket: string, path: string): Promise<OpenedFile | null>;
}

const SIGNED_URL_SECONDS = 300;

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
    files: {
      async upload(bucket, path, bytes, contentType) {
        const { error } = await client.storage.from(bucket).upload(path, bytes, { contentType, upsert: false });
        if (error) throw new RpcError('42501', 'storage: upload refused');
      },
      async open(bucket, path) {
        const { data, error } = await client.storage.from(bucket).createSignedUrl(path, SIGNED_URL_SECONDS);
        return error || !data ? null : { kind: 'redirect', url: data.signedUrl };
      },
    },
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
    files: {
      upload: (bucket, path, bytes) => stack.uploadFile(auth, bucket, path, bytes),
      async open(bucket, path) {
        const o = await stack.downloadFile(auth, bucket, path);
        return o ? { kind: 'bytes', bytes: o.bytes, contentType: o.contentType } : null;
      },
    },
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
