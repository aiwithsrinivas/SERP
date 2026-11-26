# ADR-14: AI Studio behind an AgentRuntime interface

- **Status:** Proposed. Needs a data-governance decision (OPEN_DECISIONS #20).
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

AI Studio lets staff build and run agents inside the portal. Two runtimes are viable, and government data residency rules are not yet settled: State IT approval is required before any non-public data goes to an external AI service.

## Decision

- An internal `AgentRuntime` interface lets AI Studio run on either option, so the choice can change without rebuilding the Studio (PLATFORM_CONTROL_INTEGRATIONS_AI §3.5):
  - **A. Claude Managed Agents** (proposed default): versioned agents, sessions, schedules and approvals built in. Platform tools are custom tools executed by our server with the user's JWT; write tools always ask.
  - **B. Claude Messages API + SDK tool runner:** we own the loop, schedules (`pg_cron`), approvals and storage.
- Default model `claude-opus-5-5` with adaptive thinking, an explicit effort per agent, and prompt caching of the agent's frozen instructions and tool list.
- Tools call the platform API **as the user**, so agents never see more than the user who runs them.

## Consequences

- Guardrails (§3.6): data-class redaction, prompt-injection handling (reports and files passed as data, write tools need confirmation), numbers only from tool results with source and trust level, per-run/agent/global budgets, full run log in `ai.runs` and `audit.events`.
- The pilot runs AI Studio on published and aggregate data only until State IT approves wider use.
- Public district sites have no AI (CLAUDE.md principle 10).

## References

PLATFORM_CONTROL_INTEGRATIONS_AI §3 · OPEN_DECISIONS #20 · SECURITY_DESIGN §7
