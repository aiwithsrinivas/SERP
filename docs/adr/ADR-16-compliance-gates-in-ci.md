# ADR-16: Compliance gates (SAST, SCA, DAST, SBOM, a11y, RLS lint) in CI from the first commit

- **Status:** Proposed
- **Date:** Recorded as a file 25-Nov-2026. The decision itself dates from the ARCHITECTURE §12 log (undated).

## Context

Government hosting needs a CERT-In empanelled security audit, GIGW 3.0 and WCAG 2.1 AA compliance, and OWASP ASVS Level 2 (GOVERNMENT_COMPLIANCE §1). Adding these controls late tends to produce a backlog of findings just before go-live.

## Decision

From the first commit, CI enforces (GOVERNMENT_COMPLIANCE §3):

| Control | Gate |
|---|---|
| SAST (CodeQL and/or Semgrep, ESLint security) | Block on high severity |
| Code quality (coverage ≥ 80% server code, duplication < 3%) | Block |
| SCA (`pnpm audit`, OSV, Renovate) | Block on critical/high |
| SBOM (CycloneDX) | Release artefact |
| Licence allow-list | Block |
| Secret scanning (Gitleaks) and client-bundle key scan | Block |
| DAST (OWASP ZAP baseline on staging) | Nightly + release |
| RLS coverage (`tools/rls-lint` + pgTAP matrix) | Block |
| Accessibility (axe-core in Playwright, Lighthouse a11y ≥ 95) | Block on violations |

## Consequences

- The compliance evidence pack is produced continuously from CI output (GOVERNMENT_COMPLIANCE §5).
- A PR that adds a district table without RLS, leaks a secret into a browser chunk or fails accessibility cannot merge.
- Penetration testing by a CERT-In empanelled auditor and restore drills remain release activities (SECURITY_DESIGN §8).

## References

GOVERNMENT_COMPLIANCE §1, §3, §5 · SECURITY_DESIGN §8 · CLAUDE.md (Compliance)
