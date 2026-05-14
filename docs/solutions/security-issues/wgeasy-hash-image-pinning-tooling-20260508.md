---
module: Private NAS Setup
date: 2026-05-08
problem_type: security_issue
component: tooling
symptoms:
  - "Setup hashed the VPN admin password with mutable ghcr.io/wg-easy/wg-easy"
  - "The raw VPN admin password appeared in the Docker/Node process argument list"
root_cause: incomplete_setup
resolution_type: code_fix
severity: medium
tags: [wg-easy, docker, image-pinning, password-hash, secret-handling]
---

# Troubleshooting: wg-easy Hash Image Pinning

## Problem

NAS-SEC-004 found that setup scripts generated `WG_PASSWORD_HASH` by running an unqualified
`ghcr.io/wg-easy/wg-easy` helper image and passing the raw VPN admin password as a process argument.
That made setup depend on a mutable image and exposed the secret to local process inspection.

## Environment

- Module: Private NAS Setup
- Affected Component: `start.sh`, `bin/private-nas`, `docker-compose.yml`
- Date: 2026-05-08

## Symptoms

- `start.sh` and `bin/private-nas` used the runtime `WG_EASY_VERSION` inconsistently: Compose was
  pinned, but hash generation was not.
- Hash generation used `process.argv[1]`, so the raw VPN password was part of a child process
  command line.

## What Didn't Work

**Local bcrypt fallback:** A first design considered local `node` plus `bcryptjs` when available.
- **Why it was not kept:** This repository does not vendor a trusted local bcrypt dependency, so
  resolving an arbitrary local Node module would add another supply-chain surface.

## Solution

Create a shared shell helper in `scripts/lib/wgeasy.sh` and use it from both setup entrypoints.

Key properties:

- Validate `WG_EASY_VERSION` as a safe Docker tag with optional `@sha256:<64 hex chars>`.
- Build the helper image as `ghcr.io/wg-easy/wg-easy:${WG_EASY_VERSION}`.
- Pipe the raw password over stdin to Node in the selected image.
- Escape bcrypt `$` characters for Docker Compose after hashing.
- Persist `WG_EASY_VERSION` from `bin/private-nas setup`, matching the Compose contract.

## Why This Works

The setup-time hash generator now uses the same image selector as runtime Compose. Operators can keep
a simple fixed tag such as `15`, or use `15@sha256:<digest>` when they need immutable image content
for both setup and runtime.

The raw password is no longer passed as a Docker or Node argument. The Docker command line contains
only the selected image and the hashing script, while the secret is delivered through stdin.

## Prevention

- Keep setup helper images tied to the same pinned version or digest used by runtime deployment.
- Reject image selector input that includes whitespace, shell metacharacters, full image references,
  or digest-only values.
- Avoid putting secrets in process arguments; use stdin, files with restrictive permissions, or a
  trusted in-process library.
- Add shell tests that stub Docker and verify secrets do not appear in recorded arguments.

## Verification

```bash
bash -n start.sh
bash -n bin/private-nas
bash -n scripts/lib/wgeasy.sh
bash -n scripts/test_wgeasy_helper.sh
bash scripts/test_wgeasy_helper.sh
docker-compose --env-file <tag-env> config
docker-compose --env-file <digest-env> config
```

Security scan artifact:
`/tmp/codex-security-scans/nas/19f0072870ff_20260508T140625Z_nas-sec-004-diff/report.md`

## Related Issues

No related issues documented yet.
