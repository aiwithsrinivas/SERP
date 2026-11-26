# tools/compliance-scan

Two locally runnable compliance gates (GOVERNMENT_COMPLIANCE §3–4, SECURITY_DESIGN §5).

| Command | Gate |
|---|---|
| `pnpm bundle-scan` (after `pnpm build`) | Fails if a Supabase secret key (`sb_secret_…`), a `service_role` JWT or a secret env-var name appears in any client chunk (`.next/static`) of either app, or if `apps/public-web/src` refers to `@serp/db/server` or the secret key at all |
| `pnpm --filter @serp/compliance-scan literals` (part of `pnpm lint`) | No-hard-coding rule: fails if an LGD district or mandal name appears as a literal in application code (`apps/`, `packages/`, `modules/`; tests, generated types and data are not scanned) |

`pnpm --filter @serp/compliance-scan test` covers both detectors.
