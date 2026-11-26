/** Port of the portal e2e server. Override with E2E_PORTAL_PORT so parallel worktrees do not collide (default 3101). */
export const PORT = Number(process.env.E2E_PORTAL_PORT ?? 3101);
export const ORIGIN = `http://localhost:${PORT}`;
