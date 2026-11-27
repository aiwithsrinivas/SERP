import { rmSync } from 'node:fs';
import { join } from 'node:path';

/** Leaves no cached public data of the portal's e2e database behind for the next regular public e2e run. */
export default function teardown(): void {
  for (const dir of ['.next/cache/fetch-cache', '.next/dev/cache/fetch-cache']) rmSync(join(__dirname, '..', dir), { recursive: true, force: true });
}
