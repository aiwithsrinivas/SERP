/**
 * A tiny IndexedDB store for the outbox (no dependency): database `serp-fieldapp`, object stores `outbox` (key
 * clientUuid) and `meta` (key-value: device id, last successful sync, recent sync runs). Works in the page and in tests
 * with fake-indexeddb. MOBILE_ARCHITECTURE §2 asks for encryption at rest; the browser store is not encrypted by the app
 * (OPEN_DECISIONS #268): only the user's own working items are kept, and they are cleared at sign-out.
 */
import type { OutboxItem, OutboxStore } from './outbox';

export const IDB_NAME = 'serp-fieldapp';
const VERSION = 1;

function promised<T>(req: IDBRequest<T>): Promise<T> {
  return new Promise((resolve, reject) => {
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error ?? new Error('indexeddb request failed'));
  });
}

export function openFieldDb(factory: IDBFactory = indexedDB): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const req = factory.open(IDB_NAME, VERSION);
    req.onupgradeneeded = () => {
      const db = req.result;
      if (!db.objectStoreNames.contains('outbox')) db.createObjectStore('outbox', { keyPath: 'clientUuid' });
      if (!db.objectStoreNames.contains('meta')) db.createObjectStore('meta');
    };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error ?? new Error('indexeddb open failed'));
    req.onblocked = () => reject(new Error('indexeddb blocked'));
  });
}

export class IdbStore implements OutboxStore {
  private db: Promise<IDBDatabase>;
  constructor(factory?: IDBFactory) {
    this.db = openFieldDb(factory);
  }

  private async tx<T>(store: 'outbox' | 'meta', mode: IDBTransactionMode, fn: (s: IDBObjectStore) => IDBRequest<T>): Promise<T> {
    const db = await this.db;
    const t = db.transaction(store, mode);
    const result = promised(fn(t.objectStore(store)));
    await new Promise<void>((resolve, reject) => {
      t.oncomplete = () => resolve();
      t.onerror = () => reject(t.error ?? new Error('indexeddb transaction failed'));
      t.onabort = () => reject(t.error ?? new Error('indexeddb transaction aborted'));
    });
    return result;
  }

  async put(item: OutboxItem): Promise<void> {
    await this.tx('outbox', 'readwrite', (s) => s.put(item));
  }
  async get(clientUuid: string): Promise<OutboxItem | undefined> {
    return (await this.tx('outbox', 'readonly', (s) => s.get(clientUuid))) as OutboxItem | undefined;
  }
  async all(): Promise<OutboxItem[]> {
    return (await this.tx('outbox', 'readonly', (s) => s.getAll())) as OutboxItem[];
  }
  async delete(clientUuid: string): Promise<void> {
    await this.tx('outbox', 'readwrite', (s) => s.delete(clientUuid));
  }
  async getMeta<T>(key: string): Promise<T | undefined> {
    return (await this.tx('meta', 'readonly', (s) => s.get(key))) as T | undefined;
  }
  async setMeta(key: string, value: unknown): Promise<void> {
    await this.tx('meta', 'readwrite', (s) => s.put(value, key));
  }
  async deleteMeta(key: string): Promise<void> {
    await this.tx('meta', 'readwrite', (s) => s.delete(key));
  }
}
