/** Waits until the local database is built and a district site renders (the first request builds it). */
export default async function globalSetup(): Promise<void> {
  const deadline = Date.now() + 300_000;
  while (Date.now() < deadline) {
    try {
      // eslint-disable-next-line no-restricted-properties -- test-runner port only (parallel worktrees)
      const res = await fetch(`http://localhost:${process.env.E2E_PUBLIC_PORT ?? 3102}/en`);
      if (res.ok && (await res.text()).includes('dir-card')) return;
    } catch {
      // server still starting
    }
    await new Promise((r) => setTimeout(r, 1000));
  }
  throw new Error('local public site did not become ready');
}
