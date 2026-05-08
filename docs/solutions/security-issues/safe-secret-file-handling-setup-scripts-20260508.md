---
module: Setup Scripts
date: 2026-05-08
problem_type: security_issue
component: tooling
symptoms:
  - "Generated env files can be world-readable under umask 022"
  - "JWT validation writes decoded secret material to a predictable temp path"
  - "Symlinked env-file targets can clobber attacker-chosen files"
root_cause: missing_permission
resolution_type: code_fix
severity: medium
tags: [secret-files, shell, permissions, mktemp, symlink]
---

# Safe Secret File Handling In Setup Scripts

## Problem

Setup scripts created secret-bearing env files with caller-default permissions and decoded JWT material to a fixed `/tmp` path. On multi-user hosts this can expose `.env` values or let a local attacker pre-create a symlink and clobber another file.

## Root Cause

The scripts used direct heredoc writes to `.env` files and a predictable JWT validation path. They did not force private file modes, normalize existing broad permissions, or reject symlinked secret-file targets before writing.

## Solution

- Reject symlinked env-file targets before use or overwrite.
- Create or rewrite env files through `mktemp`, then move into place and `chmod 600`.
- Tighten existing regular env files to `0600` before Docker Compose reads them.
- Create the CLI config directory as `0700`.
- Decode JWT secrets inside a `mktemp -d` directory with `0700` directory mode, `0600` file mode, and trap cleanup.
- Add a local validation script that stubs external dependencies and checks permissions, symlink behavior, and temp cleanup.

## Validation

Run:

```bash
bash -n start.sh bin/private-nas scripts/validate_secret_file_handling.sh
bash scripts/validate_secret_file_handling.sh
git diff --check
```

The validation should cover `umask 022`, existing `0644` env files, config directory `0700`, env file `0600`, rejected symlink env targets, and JWT temp cleanup on success and failure.

## Prevention

When adding setup code that handles secrets:

- Never rely on the caller's umask for secret files.
- Avoid fixed filenames under `/tmp`.
- Prefer `mktemp` plus exact cleanup of the created path.
- Reject symlinked secret-file targets before writing.
- Add shell validation that proves modes and cleanup without printing secret values.

## Related Artifacts

- Plan: `docs/plans/2026-05-08-fix-safe-secret-files-plan.md`
- Validation script: `scripts/validate_secret_file_handling.sh`
- Security scan: `/tmp/codex-security-scans/nas/19f0072_20260508T140751Z_nas-sec-006-safe-secret-files/report.md`
