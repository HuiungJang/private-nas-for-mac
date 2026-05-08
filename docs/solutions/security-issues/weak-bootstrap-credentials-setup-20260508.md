---
module: Private NAS Setup
date: 2026-05-08
problem_type: security_issue
component: tooling
symptoms:
  - "First-run setup offered admin123 as the VPN admin password default"
  - "First-run setup offered change_me_now as the backend bootstrap admin password default"
  - "Existing .env files with weak bootstrap admin passwords passed preflight"
root_cause: incomplete_setup
resolution_type: code_fix
severity: medium
tags: [bootstrap-credentials, default-passwords, setup-scripts, preflight]
---

# Weak Bootstrap Credentials In Setup Scripts

## Problem

The setup scripts accepted predictable operator credentials during first-run configuration. If an
operator pressed Enter at the prompts, `admin123` could become the wg-easy admin password and
`change_me_now` could become the backend bootstrap admin password. The backend bootstrap admin
requires a password change after first login, but the initial predictable login still creates an
exposure window.

Existing `.env` files were also only checked for presence, so stale weak bootstrap values could pass
preflight and start the stack.

## Root Cause

The scripts optimized first-run convenience with static fallback values instead of generating secure
operator-specific values. Preflight validated that the bootstrap password existed, but it did not
block known weak defaults or placeholder values.

## Solution

- Added source-safe password policy helpers to `start.sh` and `bin/private-nas`.
- Replaced static prompt defaults with locally generated `openssl rand -hex 18` suggestions.
- Made empty interactive input resolve to the generated suggestion.
- Made non-interactive prompt paths fail closed instead of choosing defaults.
- Rejected blank, short, known weak, and placeholder setup credentials.
- Added `start.sh` preflight rejection for weak existing `APP_SECURITY_BOOTSTRAP_ADMIN_PASSWORD`.
- Updated `.env.example`, README, and security docs so examples no longer present weak live values.
- Added `scripts/test_bootstrap_credentials.sh` for the core policy edge cases.

## Prevention

For future setup-script work:

- Do not use live default passwords for credential prompts.
- Generate strong local suggestions when interactive convenience is needed.
- Validate existing config files in preflight, not only newly prompted values.
- Keep first-login password change as defense-in-depth, not as the primary bootstrap credential control.
- Add source-safe script helpers so shell behavior can be tested without starting Docker.

## Verification

```bash
bash -n start.sh bin/private-nas scripts/test_bootstrap_credentials.sh
bash scripts/test_bootstrap_credentials.sh
```

The diff-focused Codex Security scan for this fix reported no introduced findings:
`/tmp/codex-security-scans/nas/19f0072_20260508T140700Z_nas-sec-005-diff/report.md`.
