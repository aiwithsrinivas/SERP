import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve, sep } from 'node:path';
import type { PGlite } from '@electric-sql/pglite';
import { EVIDENCE_BUCKET, EVIDENCE_PATH } from '@serp/db/field';
import { withClaims, type Claims } from './database';

/**
 * LOCAL ONLY stand-in for Supabase Storage (ADR-22): private buckets as folders under `<dataDir>/storage/<bucket>/`.
 * Every upload and download is decided by the SAME SQL rule the storage.objects policies use on Supabase
 * (authz.field_evidence_object for the field-evidence bucket), called with the user's claims inside one transaction,
 * so RLS and scope apply exactly as on the hosted path. Objects are never overwritten (insert only) and never deleted.
 * No secret is involved; nothing here is reachable from client code (the portal calls it from server-only modules).
 */

/** Storage rule per bucket: the SQL function (fixed list, never from input) and the path shape it accepts. */
const BUCKETS: Record<string, { rule: string; path: RegExp }> = {
  [EVIDENCE_BUCKET]: { rule: 'authz.field_evidence_object', path: EVIDENCE_PATH },
};

const TYPES: Record<string, string> = { jpg: 'image/jpeg', png: 'image/png', webp: 'image/webp', pdf: 'application/pdf' };

export class LocalStorageRefused extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'LocalStorageRefused';
  }
}

export interface StoredObject {
  bytes: Uint8Array;
  contentType: string;
}

export interface LocalFileStore {
  /** Upload (insert only) as the user of `claims`; refused unless the storage rule allows 'insert' for this path. */
  upload(claims: Claims, bucket: string, path: string, bytes: Uint8Array): Promise<void>;
  /** Download as the user of `claims`; null when the rule refuses 'select' or the object is missing. */
  download(claims: Claims, bucket: string, path: string): Promise<StoredObject | null>;
}

export function createLocalFileStore(db: PGlite, dataDir: string): LocalFileStore {
  const root = resolve(dataDir, 'storage');

  function target(bucket: string, path: string): { file: string; rule: string } {
    const spec = Object.hasOwn(BUCKETS, bucket) ? BUCKETS[bucket] : undefined;
    if (!spec || !spec.path.test(path)) throw new LocalStorageRefused('local storage: unknown bucket or path');
    const file = resolve(root, bucket, ...path.split('/'));
    if (!file.startsWith(resolve(root, bucket) + sep)) throw new LocalStorageRefused('local storage: path outside the bucket');
    return { file, rule: spec.rule };
  }

  async function allowed(claims: Claims, rule: string, bucket: string, path: string, action: 'insert' | 'select'): Promise<boolean> {
    // `rule` comes from the fixed BUCKETS table above, never from input; bucket, path and action are parameters.
    const rows = await withClaims(db, claims, (tx) => tx.query<{ ok: boolean }>(`select ${rule}($1, $2, $3) as ok`, [bucket, path, action]));
    return rows.rows[0]?.ok === true;
  }

  return {
    async upload(claims, bucket, path, bytes) {
      const { file, rule } = target(bucket, path);
      if (!(await allowed(claims, rule, bucket, path, 'insert'))) throw new LocalStorageRefused('local storage: upload not allowed');
      if (existsSync(file)) throw new LocalStorageRefused('local storage: the object already exists');
      mkdirSync(dirname(file), { recursive: true });
      writeFileSync(file, bytes, { flag: 'wx' });
    },
    async download(claims, bucket, path) {
      const { file, rule } = target(bucket, path);
      if (!(await allowed(claims, rule, bucket, path, 'select'))) return null;
      if (!existsSync(file)) return null;
      const ext = path.slice(path.lastIndexOf('.') + 1);
      return { bytes: new Uint8Array(readFileSync(file)), contentType: TYPES[ext] ?? 'application/octet-stream' };
    },
  };
}

export const localStorageRoot = (dataDir: string) => join(dataDir, 'storage');
