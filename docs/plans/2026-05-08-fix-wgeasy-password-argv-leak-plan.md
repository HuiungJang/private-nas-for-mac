---
title: "fix: Remove wg-easy password argv exposure"
type: fix
status: completed
date: 2026-05-08
---

# fix: Remove wg-easy password argv exposure

## Overview

Fix the two low-severity security findings from the open PR scan:

- PR #243 `codex/nas-sec-005-strong-bootstrap-defaults`
- PR #244 `codex/nas-sec-006-safe-secret-files`

Both branches still pass the raw wg-easy VPN admin password to `docker run` as a command-line argument while generating `WG_PASSWORD_HASH`. The fix is to reuse the safe pattern already implemented in PR #242: validate the wg-easy image reference, run the selected image with `docker run -i`, and pipe the raw password over stdin so it does not appear in process argv.

## Problem Statement / Motivation

The current vulnerable pattern appears in both `start.sh` and `bin/private-nas` in the affected PR branches:

```bash
docker run --rm --entrypoint node ghcr.io/wg-easy/wg-easy \
  -e 'console.log(require("bcryptjs").hashSync(process.argv[1], 10))' "$wg_password"
```

Even when the password is generated strongly or `.env` file permissions are locked down, process arguments can be visible to other local users or low-privileged local processes during setup. This leaks a VPN control-plane credential outside the intended operator boundary.

## Proposed Solution

Use PR #242's `scripts/lib/wgeasy.sh` helper pattern in both affected branches without merging the rest of PR #242:

- Copy only `scripts/lib/wgeasy.sh` and the focused helper regression test if needed.
- Source the helper from `start.sh` and `bin/private-nas`.
- Validate `WG_EASY_VERSION` before using it.
- Generate `WG_PASSWORD_HASH` with `wgeasy_generate_compose_password_hash "$password" "$WG_EASY_VERSION"`.
- Ensure the helper sends the raw password over stdin to `docker run -i`.
- Add/extend shell tests with a stubbed `docker` command that records argv and stdin for both real setup entrypoints.
- Preserve each branch's existing behavior:
  - PR #243: generated strong operator passwords and bootstrap credential preflight rejection.
  - PR #244: `.env`/CLI config permission hardening, symlink rejection, atomic writes, and JWT temp-file handling.

## Technical Considerations

- Keep the change branch-local: do not merge unrelated PR #242 functionality beyond the minimal helper needed to remove argv exposure.
- The helper must accept both plain tags like `15` and immutable references like `15@sha256:<64 hex chars>`.
- Use `printf '%s' "$password"` rather than `echo` so special characters and trailing behavior are deterministic.
- Do not log or echo raw test secrets.
- Treat this as a local setup-time process metadata leak: it protects against same-host process-list observation during setup, not against root, shell tracing, or debugger access.
- Tests should assert both sides of the safety property:
  - raw password is absent from recorded docker argv
  - raw password is supplied through stdin to the stubbed docker command
- Tests should assert the stubbed docker invocation includes `-i`, `--entrypoint node`, and the validated wg-easy image reference.
- Existing `.env` escaping with `sed 's/\$/\$\$/g'` must be preserved for Compose compatibility.

## System-Wide Impact

- **Interaction graph**: interactive setup prompts call the hash helper, which invokes a temporary `docker run` container and writes only the escaped bcrypt hash into `.env`.
- **Error propagation**: invalid `WG_EASY_VERSION`, missing Docker, or helper failure should abort setup before writing an incomplete secret file.
- **State lifecycle risks**: PR #244 uses temp files and atomic moves for secret files; the helper must not create persistent secret files.
- **API surface parity**: both `./start.sh` and `bin/private-nas setup` expose the same hash-generation behavior and both must be fixed.
- **Integration test scenarios**: shell tests should source the real scripts, stub `docker`, and validate argv/stdin behavior without requiring real Docker.
- **Existing config validation**: `start.sh` preflight and CLI paths that use an existing env file should reject missing or invalid `WG_EASY_VERSION` before Compose uses it.

## Implementation Plan

### Phase 1: PR #243 branch

- [x] Add `scripts/lib/wgeasy.sh` using the stdin-based helper pattern.
- [x] Update `start.sh` to source the helper, validate `WG_EASY_VERSION`, and generate the hash via stdin.
- [x] Update `bin/private-nas` to source the helper, prompt/persist `WG_EASY_VERSION`, validate existing config where applicable, and generate the hash via stdin.
- [x] Extend `scripts/test_bootstrap_credentials.sh` to exercise both `start.sh` and `bin/private-nas setup` with a stubbed docker command that records argv/stdin.
- [x] Run `bash scripts/test_bootstrap_credentials.sh`.
- [x] Run `bash scripts/test_wgeasy_helper.sh` if a new helper test is added.

### Phase 2: PR #244 branch

- [x] Add `scripts/lib/wgeasy.sh` using the stdin-based helper pattern.
- [x] Update `start.sh` to source the helper, validate `WG_EASY_VERSION`, and generate the hash via stdin while preserving secret-file permission hardening.
- [x] Update `bin/private-nas` to source the helper, prompt/persist `WG_EASY_VERSION`, validate existing config where applicable, and generate the hash via stdin while preserving CLI config hardening.
- [x] Extend `scripts/validate_secret_file_handling.sh` to assert both real setup entrypoints keep the raw VPN password out of docker argv and pass it only through stdin.
- [x] Run `bash scripts/validate_secret_file_handling.sh`.
- [x] Run `bash scripts/test_wgeasy_helper.sh` if a new helper test is added.

### Phase 3: Verification and shipping

- [x] Confirm both worktrees are clean before and after commits.
- [x] Commit PR #243 with a focused message, then push `codex/nas-sec-005-strong-bootstrap-defaults`.
- [x] Commit PR #244 with a focused message, then push `codex/nas-sec-006-safe-secret-files`.
- [x] Re-run CI checks or inspect GitHub PR checks after push if time permits.

## Acceptance Criteria

- [x] No affected branch passes the raw VPN admin password as a docker command-line argument.
- [x] Both `start.sh` and `bin/private-nas` use the same stdin-based helper path.
- [x] `WG_EASY_VERSION` is validated before image reference construction.
- [x] Hash generation failure aborts setup before writing `.env` or `$ENV_FILE`.
- [x] Tests fail if the raw password appears in docker argv.
- [x] Tests confirm docker receives the password through stdin.
- [x] Tests prove both real setup entrypoints moved off `process.argv[1]`, not only the helper.
- [x] Existing hardening behavior in PR #243 and PR #244 remains intact.
- [x] Changes are committed and pushed to the two affected PR branches.

## Success Metrics

- Security scan finding is no longer reproducible with the previous stubbed-docker PoC.
- Branch tests pass locally.
- GitHub CI remains green after the pushes.

## Dependencies & Risks

- PR #243 and PR #244 are independent branches, so the same conceptual fix must be applied twice.
- The helper copied from PR #242 must not accidentally drop each branch's separate hardening changes.
- Shell tests should avoid printing raw secrets in failure logs.
- Using `docker run -i` requires the helper to read exactly stdin and not depend on interactive TTY behavior.

## Sources & References

- Security scan report: `/tmp/codex-security-scans/nas/open-prs-20260508T1430Z/report.md`
- Safe local implementation: `/Users/heeung/.codex/worktrees/c8cd/nas/.worktrees/codex/nas-sec-004-wgeasy-image-pinning/scripts/lib/wgeasy.sh`
- Learning: `/Users/heeung/.codex/worktrees/c8cd/nas/.worktrees/codex/nas-sec-004-wgeasy-image-pinning/docs/solutions/security-issues/wgeasy-hash-image-pinning-tooling-20260508.md`
- Docker docs: https://docs.docker.com/engine/swarm/secrets/
- OWASP Secrets Management Cheat Sheet: https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html
