---
title: "fix: Harden bootstrap credential defaults"
type: fix
status: completed
date: 2026-05-08
---

# fix: Harden bootstrap credential defaults

## Overview

NAS-SEC-005 found that first-run setup can accept predictable defaults for operator credentials:
`admin123` for the wg-easy admin password and `change_me_now` for the backend bootstrap admin.
The backend already forces the bootstrap admin to change password after first login, but that is not
a substitute for a strong initial secret.

## Targeted Deepening

- Empty input must accept a generated strong suggestion, not a static default.
- Known weak/default values must be rejected: empty, `admin123`, `change_me_now`, `password`,
  `password123`, `changeme`, `default`, and placeholder values.
- Generated suggestions must come from local randomness (`openssl rand`) and pass the same policy.
- Non-interactive setup must not silently fall back to static weak credentials.
- Existing `.env` preflight must reject missing, blank, weak, or placeholder
  `APP_SECURITY_BOOTSTRAP_ADMIN_PASSWORD` before services start.
- Bootstrap admin creation must keep `mustChangePassword=true`.

## Implementation Plan

- [x] Create this concise workflows-plan plan and deepen it with targeted credential/default-password insights.
- [x] Add source-safe password generation/validation helpers to `start.sh`.
- [x] Replace static VPN/admin bootstrap prompt defaults in `start.sh` with generated suggestions.
- [x] Reject weak existing bootstrap admin passwords during `start.sh` preflight.
- [x] Harden `bin/private-nas` VPN admin password prompt without broadening scope to other findings.
- [x] Update `.env.example`, README, and security docs to remove weak sample credentials.
- [x] Add focused shell tests for empty input, known weak defaults, generated suggestions,
  non-interactive behavior, existing `.env` preflight, and bootstrap admin must-change-password coverage.
- [x] Run feasible shell syntax checks and script/static tests.
- [x] Run a bounded diff-focused Codex Security scan artifact against main and fix introduced issues.
- [x] Write exactly one `docs/solutions/security-issues/` compound doc for this fix.
- [x] Commit and push `codex/nas-sec-005-strong-bootstrap-defaults`.

## Validation

- `bash -n start.sh bin/private-nas`
- Focused shell tests for password helpers and preflight behavior.
- Relevant backend test or static assertion confirming bootstrap admin `mustChangePassword=true`.
- Diff-focused security scan report under `/tmp/codex-security-scans/nas/`.

## References

- Original report: `/tmp/codex-security-scans/nas/644d83ed9108_20260508T122700Z/report.md`
- Files in scope: `start.sh`, `bin/private-nas`, `.env.example`, README/docs, focused tests.
- Guidance used: NIST/OWASP default-password guidance favoring blocklists for known weak choices
  and strong randomly generated operator secrets.
