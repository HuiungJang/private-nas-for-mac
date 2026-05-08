---
title: fix: Safe Secret File Handling
type: fix
status: active
date: 2026-05-08
---

# fix: Safe Secret File Handling

## Overview

Fix NAS-SEC-006 by making setup-generated secret files private by default and replacing predictable JWT validation temp handling with non-clobbering, automatically cleaned up temporary files.

## Problem Statement

The security scan at `/tmp/codex-security-scans/nas/644d83ed9108_20260508T122700Z/report.md` validated two unsafe local filesystem behaviors:

- `start.sh` and `bin/private-nas` can create secret-bearing `.env` files as `0644` under a common `umask 022`.
- `start.sh` decodes `JWT_SECRET` into predictable `/tmp/nas_jwt_secret.bin`, allowing symlink clobbering on multi-user hosts.

The scope is intentionally limited to safe secret-file handling for `start.sh` and `bin/private-nas`: env file creation, config directory permissions, JWT validation temp handling, documentation, and feasible local tests. This plan must not intentionally fix wg-easy image pinning or weak default passwords except where directly necessary for file safety.

## Local Research

- `start.sh` creates `.env` with a heredoc and validates JWT material by writing to `/tmp/nas_jwt_secret.bin`.
- `bin/private-nas` stores user config at `$HOME/.config/private-nas/.env` after `mkdir -p "$CONFIG_DIR"`.
- `README.md`, `docs/WIKI.md`, and `docs/wiki/SECURITY.md` document `.env` setup and should mention restrictive permissions.
- No existing `docs/solutions/` learnings or `docs/brainstorms/` documents were present for this topic.
- Project guidance in `CLAUDE.md` and `Guide.md` requires tests/validation and markdown planning.

## Deepen-Plan Analysis

### Section Manifest

- **Secret env file creation**: harden creation and rewrite paths in both setup entry points.
- **Existing file normalization**: correct regular-file modes before Docker reads secrets.
- **Config directory permissions**: make `$HOME/.config/private-nas` private even when it already exists.
- **JWT validation temp handling**: remove predictable `/tmp` usage and guarantee cleanup.
- **Symlink clobber prevention**: reject symlinked env targets and rely on `mktemp` for validation scratch files.
- **Docs and validation**: document expected permissions and add non-secret local checks.

### Matched Skill Findings

- `security-sentinel`: treat local multi-user filesystem access as a sensitive data exposure problem. Validate symlink, mode, and cleanup behavior, not just happy-path setup.
- `code-simplicity-reviewer`: keep shell helpers small and specific; avoid a reusable framework for two scripts.
- `spec-flow-analyzer`: setup has three user paths that all need consistent behavior: first run, existing config, and explicit overwrite/reconfigure.

### Edge Case Matrix

| Edge Case | Expected Behavior |
| --- | --- |
| Caller `umask 022` | New env files still end as `0600`. |
| Existing regular `.env` is `0644` | Startup/setup tightens it to `0600` before use. |
| Existing config directory is broader than `0700` | `bin/private-nas` changes it to `0700`. |
| Env target is a symlink | Script refuses to write or use it and leaves link target untouched. |
| JWT decode succeeds | Temp file is random, private, and deleted before return. |
| JWT decode fails | Temp file is deleted before return. |
| Attacker pre-creates `/tmp/nas_jwt_secret.bin` symlink | Script never writes that path. |

## Proposed Solution

Use shell-level safeguards that work even under permissive caller umasks:

- Create config directories with mode `0700`.
- Create or rewrite secret-bearing env files with `umask 077` and enforce `chmod 600` after writing.
- Refuse unsafe existing env-file paths before overwriting if the target is a symlink.
- Normalize existing env-file permissions during startup/setup without printing secret values.
- Replace predictable JWT temp path usage with `mktemp`, restrictive permissions, and `trap` cleanup.
- Document expected `.env` and config-directory permissions.
- Add local shell tests that exercise permission and symlink-clobber behavior without real secrets.

## Technical Approach

### Shell Safety Patterns

- Add small helpers instead of inlining permission logic in multiple branches:
  - `ensure_private_env_file_permissions <path>`
  - `reject_symlink_target <path>`
  - `ensure_private_config_dir <path>`
  - `write_private_env_file <path>` or a localized `umask 077` block
  - `make_jwt_temp_file` inside `validate_jwt_secret`
- Use `install -d -m 700` when available or `mkdir -p` followed by `chmod 700` for portability.
- Avoid broad cleanup globbing. Cleanup only the exact `mktemp` file created during JWT validation.
- Keep validation output generic and avoid echoing actual env values or generated secrets.

### System-Wide Impact

- **Interaction graph**: User runs `./start.sh` or `private-nas setup/start`; scripts read/write env files, then Docker Compose consumes those files.
- **Error propagation**: Permission failures should stop setup early via `set -euo pipefail` in `start.sh`; `bin/private-nas` should return before Docker starts if config cannot be secured.
- **State lifecycle risks**: Failed env creation should not leave a world-readable secret file. JWT validation temp cleanup should run on success and failure.
- **API surface parity**: Both root `.env` setup and Homebrew-style `$HOME/.config/private-nas/.env` setup need equivalent file safety.
- **Integration test scenarios**: Run scripts in temporary directories/HOME values under `umask 022`, feed deterministic input, and assert file modes and symlink behavior.

## Acceptance Criteria

- [x] `start.sh` creates `.env` as `0600` under `umask 022`.
- [x] `start.sh` tightens existing regular `.env` files to `0600`.
- [x] `start.sh` refuses to use a symlink `.env` target.
- [x] `start.sh` validates JWT secrets without `/tmp/nas_jwt_secret.bin` or any other predictable fixed temp path.
- [x] JWT validation temp files are removed on success and decode failure.
- [x] `bin/private-nas` creates `$HOME/.config/private-nas` as `0700`.
- [x] `bin/private-nas` creates `$HOME/.config/private-nas/.env` as `0600` under `umask 022`.
- [x] `bin/private-nas` tightens existing regular config env files to `0600`.
- [x] `bin/private-nas` refuses to overwrite symlinked config env files.
- [x] Docs mention expected secret-file and config-directory permissions.
- [x] Local validation covers permissions, temp cleanup, and symlink-clobber prevention without leaking generated secrets.
- [x] Diff-scoped Codex Security scan against `main` completes with no introduced reportable findings.

## Testing Plan

- [x] Run `bash -n start.sh bin/private-nas` and any new shell test scripts.
- [x] Add a local validation script that stubs external commands where needed and uses disposable temp directories.
- [x] Verify no secret values are echoed in validation output.
- [x] Verify no `/tmp/nas_jwt_secret.bin` path remains in runtime scripts.
- [x] Run a diff-scoped security scan for `main...HEAD` after implementation.

## Dependencies & Risks

- Shell portability differs between macOS and Linux for `stat`; validation scripts should use portable checks or isolate platform-specific mode reads.
- `bin/private-nas` currently lacks strict shell mode, so helper functions must fail explicitly and return non-zero on unsafe paths.
- `mktemp` behavior differs slightly across platforms; use the portable template form `${TMPDIR:-/tmp}/nas-jwt.XXXXXX`.
- Avoid changing unrelated security findings such as wg-easy image pinning or weak bootstrap defaults.

## Sources & References

- Security finding: `/tmp/codex-security-scans/nas/644d83ed9108_20260508T122700Z/report.md`
- Root setup script: `start.sh`
- CLI setup wrapper: `bin/private-nas`
- Setup docs: `README.md`, `docs/WIKI.md`, `docs/wiki/SECURITY.md`
