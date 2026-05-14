---
title: fix: Pin wg-easy hash image and protect VPN password hashing
type: fix
status: active
date: 2026-05-08
---

# fix: Pin wg-easy hash image and protect VPN password hashing

## Problem

NAS-SEC-004 reports that `start.sh` and `bin/private-nas` hash the VPN admin password by running
mutable `ghcr.io/wg-easy/wg-easy` and passing the raw password as a process argument. Runtime
`docker-compose.yml` already uses `WG_EASY_VERSION`, but setup-time hashing does not.

## Targeted Deepening

- **Selected version for hash image**: build the hash helper image from the same `WG_EASY_VERSION`
  that runtime Compose uses.
- **Digest pinning**: allow `WG_EASY_VERSION=15@sha256:<64 hex chars>` so setup and runtime can use
  a tag plus immutable digest without adding a second env var.
- **Secret handling**: feed the password over stdin to bcrypt instead of `process.argv` or Docker
  command arguments.
- **Trusted bcrypt path**: this repo does not provide a trusted local bcrypt dependency, so use the
  selected pinned wg-easy image rather than resolving arbitrary local Node modules.
- **Shell safety**: validate `WG_EASY_VERSION`, quote Docker/Compose inputs, and keep Compose `$`
  escaping for bcrypt hashes.

## Implementation Tasks

- [x] Add a shared shell helper for `WG_EASY_VERSION` validation, image reference construction,
  Compose hash escaping, and stdin-based hash generation.
- [x] Update `start.sh` to use the helper and fail fast on invalid `WG_EASY_VERSION`.
- [x] Update `bin/private-nas` to prompt for/write `WG_EASY_VERSION` and use the same helper.
- [x] Update docs for tag and `tag@sha256` pinning.
- [x] Add focused shell helper tests that do not run Docker.
- [x] Run shell syntax checks and feasible static tests.
- [x] Run a diff-focused Codex Security scan against `main`.
- [x] Create exactly one `docs/solutions/security-issues/` compound doc.
- [x] Commit and push `codex/nas-sec-004-wgeasy-image-pinning`.

## Acceptance Criteria

- [x] No setup script runs unqualified `ghcr.io/wg-easy/wg-easy` for hashing.
- [x] Hash generation uses stdin for the raw VPN password.
- [x] `WG_EASY_VERSION` accepts safe tags and `tag@sha256:<digest>` and rejects unsafe input.
- [x] Docs describe digest pinning and note that digest updates are required for upgrades.
- [x] Tests/checks and security scan artifacts are recorded.

## Sources

- Original finding: `/tmp/codex-security-scans/nas/644d83ed9108_20260508T122700Z/report.md`
- Existing runtime image pinning: `docker-compose.yml`
- Existing scripts: `start.sh`, `bin/private-nas`
- Existing runbook: `docs/vpn_operations_runbook.md`
