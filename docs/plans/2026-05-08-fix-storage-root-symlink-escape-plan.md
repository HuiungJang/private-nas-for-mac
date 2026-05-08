---
title: fix: Storage root symlink escape
type: fix
status: completed
date: 2026-05-08
---

# fix: Storage Root Symlink Escape

## Enhancement Summary

**Deepened on:** 2026-05-08

**Sections enhanced:** Research Summary, Proposed Solution, Technical Approach, Acceptance Criteria, Implementation Checklist, Risks and Mitigations.

**Research/review inputs used:** workflows-plan local research, the original NAS-SEC-001 report, existing adapter/tests, and targeted Java NIO filesystem security review. Per bounded execution, no exhaustive skill or agent discovery was performed.

### Key Improvements

1. Make symlink handling an explicit policy: storage APIs reject symlinks in every user-controlled path component.
2. Split target resolution by operation type: existing targets, creatable targets, and child entries discovered while listing.
3. Add concrete regression coverage for symlinked files, symlinked parents, root path behavior, nonexistent paths, upload/write, retrieve/read, list, move, delete, and create-directory.

## Overview

Fix NAS-SEC-001 by hardening backend filesystem storage confinement in `LocalFileSystemAdapter`. The current adapter lexically normalizes requested paths and checks `startsWith(rootPath)`, but subsequent `Files.*` calls follow symbolic links by default. A symlink inside the configured storage root can therefore route reads, writes, listing, moves, deletion checks, and upload status operations outside the NAS root.

## Problem Statement

`LocalFileSystemAdapter#resolveTarget` protects against direct `../` traversal, but it does not validate every existing path component against symlink traversal. The security scan validated read and write escape proofs using symlinks beneath the root.

This matters because the backend is the boundary between authenticated NAS users and the host-mounted filesystem. The fix must keep every backend file storage operation confined to the configured root, including operations whose target does not exist yet.

## Research Summary

- Repo structure follows backend hexagonal/DDD boundaries. The fix belongs in the infrastructure adapter: `backend/src/main/java/com/manas/backend/context/file/infrastructure/fs/LocalFileSystemAdapter.java`.
- Existing storage tests are focused in `backend/src/test/java/com/manas/backend/context/file/infrastructure/fs/LocalFileSystemAdapterTest.java`.
- `FileStoragePort` exposes list, delete, move, create directory, save, retrieve, exists, get file size, and disk-space operations.
- No `docs/brainstorms` or `docs/solutions` directory exists in this worktree, so there are no prior brainstorms or institutional learnings to carry forward.
- Official Java NIO documentation confirms that `Files.exists`, `Files.isDirectory`, `Files.isRegularFile`, `Files.readAttributes`, and related APIs follow symbolic links by default unless `LinkOption.NOFOLLOW_LINKS` is supplied. `Path#toRealPath` resolves symbolic links by default, and `SecureDirectoryStream` is the stronger race-resistant primitive where supported by the filesystem.
- Targeted filesystem security finding: resolving only the final target real path is insufficient for nonexistent upload/create targets; the nearest existing parent must be validated without following symlinks.
- Targeted implementation finding: per-component `NOFOLLOW_LINKS` checks add one metadata read per path segment, which is acceptable for security-sensitive operations. Listing should avoid expensive recursive real-path checks and validate only immediate entries with no-follow metadata.

## Proposed Solution

Reject symlinks as storage path components. Keep the API contract simple: the NAS storage namespace contains regular directories and files only; symlinks beneath the storage root are not traversable through file APIs.

Implementation should:

- Resolve the configured root to a canonical real path and ensure it exists.
- Continue treating request paths as root-relative, including leading-slash logical paths.
- Validate existing path components with `NOFOLLOW_LINKS` so any symlinked file or parent directory is rejected before operation-specific file access.
- Support nonexistent leaf paths for `save` and `createDirectory` by validating the nearest existing parent and rejecting symlink parents.
- Use `NOFOLLOW_LINKS` for existence, directory, regular-file, and metadata checks where the target path is expected to be inside the storage namespace.
- Avoid following symlinks in list metadata. Symlink entries should be rejected or skipped rather than shown as their outside targets.
- Preserve current behavior for direct path traversal attempts, missing files, duplicate destinations, directory retrieval, sorting, breadcrumbs, and root listings.

### Research Insights

**Best practices:**

- Use `LinkOption.NOFOLLOW_LINKS` for existence and metadata checks that decide whether storage access is allowed.
- Treat symlink rejection as a storage policy rather than trying to classify "safe" symlink targets. That avoids later policy drift and cross-platform inconsistencies.
- Keep logical paths relative to the configured root even when clients send leading slashes.

**Common pitfalls to avoid:**

- Do not call `Files.isDirectory(path)` or `Files.readAttributes(path, BasicFileAttributes.class)` without `NOFOLLOW_LINKS` during security checks.
- Do not let `Files.createDirectories(destination.getParent())` run before the parent chain has been proven free of symlinks.
- Do not decide `exists` or upload status by following a symlink; that can leak outside-root file existence and size.
- Do not expose symlink entries in directory listings as if they were regular files or directories.

## Technical Approach

### Storage Boundary

- Introduce a canonical `rootPath` based on `toRealPath()` instead of a lexical absolute path.
- Keep a helper that builds the lexical target under root and rejects direct traversal before touching the filesystem.
- Add helpers for:
  - existing target resolution: all components including leaf must exist and no component may be a symlink;
  - creatable target resolution: all existing parents must stay under root and no existing parent may be a symlink; the leaf may be absent;
  - parent validation for `move` and `save` before creating missing directories.
- Convert I/O failures during confinement checks to existing exception types where appropriate, while preserving `SecurityException` for boundary violations.

Recommended helper contract:

```java
private Path resolveLexicalTarget(String pathString)
private Path resolveExistingTarget(String pathString)
private Path resolveCreatableTarget(String pathString)
private BasicFileAttributes readNoFollowAttributes(Path path)
private boolean existsNoFollow(Path path)
private void ensureNoSymlinkAncestors(Path path, boolean leafMustExist)
```

The exact names can change during implementation, but the separation matters:

- lexical resolution rejects direct traversal and keeps absolute-looking logical paths relative to root;
- existing target resolution is used by read/list/delete/source move/file size;
- creatable target resolution is used by upload/create-directory/destination move;
- no-follow metadata is the only metadata used for security decisions.

### Operation Mapping

- `retrieve`: require existing confined regular file; reject symlink files and symlink parents.
- `listDirectory`: require existing confined directory; reject symlink directories and symlink parents; skip symlink entries.
- `save`: require creatable confined target; reject symlink parents; write only when target does not exist with `NOFOLLOW_LINKS` checks.
- `createDirectory`: require creatable confined target; reject symlink parents.
- `move`: require confined existing source and confined creatable destination; reject symlink source, symlink parents, and symlink destinations.
- `delete`: require confined existing target; reject symlink targets and symlink parents before deletion.
- `exists` and `getFileSize`: report only confined, non-symlink namespace entries.
- `getAvailableDiskSpace`: operate on canonical root.

### Concrete Edge Case Matrix

| Operation | Edge case | Expected result |
|---|---|---|
| root path | `null`, blank, and `/` | Resolve to storage root; list root succeeds when root exists. |
| direct traversal | `/../outside.txt` | Throw `SecurityException`; no filesystem read/write outside root. |
| retrieve/read | `/link.txt` where `link.txt` points outside root | Throw `SecurityException`; outside file is not opened. |
| retrieve/read | `/linked-parent/secret.txt` where `linked-parent` points outside root | Throw `SecurityException`; outside file is not opened. |
| retrieve/read | normal nonexistent file | Preserve `ResourceNotFoundException`. |
| upload/write | `/linked-parent/new.txt` where parent is a symlink outside root | Throw `SecurityException`; outside file is not created. |
| upload/write | `/missing-parent/new.txt` with no symlink ancestors | Create normal parent directories under root and save file. |
| upload/write | destination leaf already exists as symlink | Throw `IllegalArgumentException` or `SecurityException`; do not follow/overwrite target. |
| create-directory | `/linked-parent/newdir` where parent is symlink | Throw `SecurityException`; outside directory is not created. |
| create-directory | `/missing-parent/newdir` with no symlink ancestors | Create normal directories under root. |
| list | `/linked-dir` where `linked-dir` is a symlink outside root | Throw `SecurityException`; outside entries are not listed. |
| list | root containing symlink entry | Listing succeeds but symlink entry is skipped, not followed. |
| move | source is symlink file | Throw `SecurityException`; symlink target is not moved. |
| move | source path contains symlink parent | Throw `SecurityException`; outside source is untouched. |
| move | destination parent is symlink | Throw `SecurityException`; source remains in place and outside destination is not created. |
| move | destination nonexistent normal parent | Create normal destination parent under root and move. |
| delete | target is symlink file | Throw `SecurityException`; symlink target and symlink are not deleted through NAS API. |
| delete | target path contains symlink parent | Throw `SecurityException`; outside file is not deleted. |
| exists | symlink file pointing outside root | Return `false` or throw `SecurityException`; do not leak outside target existence. Prefer `false` for status-style API compatibility. |
| getFileSize | symlink file pointing outside root | Throw `SecurityException` or non-directory invalid exception; do not return outside target size. Prefer `SecurityException`. |

## System-Wide Impact

- **Interaction graph**: Controllers/services continue to call `FileStoragePort`; the confinement behavior remains centralized in `LocalFileSystemAdapter`.
- **Error propagation**: Existing `SecurityException`, `ResourceNotFoundException`, `IllegalArgumentException`, and `FileOperationException` paths should remain compatible with current service/controller tests.
- **State lifecycle risks**: Upload and move create parent directories. Parent creation must not occur through symlinked ancestors. Failed upload checksum cleanup must not delete outside-root files.
- **API surface parity**: FileController/AdminFileController operations that route through storage inherit the fix. Preview and upload checksum verification inherit retrieve/delete hardening.
- **Integration test scenarios**: Regression tests need to cover adapter-level behavior because service tests mock `FileStoragePort`.

## Acceptance Criteria

- [x] Direct `../` path traversal remains blocked.
- [x] `retrieve` rejects a symlinked file under root pointing outside root.
- [x] `retrieve` rejects a file under a symlinked parent directory.
- [x] `save` rejects writes through a symlinked parent directory and does not create/overwrite outside-root files.
- [x] `createDirectory` rejects creation through a symlinked parent directory.
- [x] `listDirectory` rejects listing a symlinked directory and does not expose outside-root symlink entries.
- [x] `move` rejects moving from symlinked source files or symlinked source parents.
- [x] `move` rejects moving into symlinked destination parents.
- [x] `delete` rejects deleting symlink targets and files under symlinked parents.
- [x] `exists` and `getFileSize` do not follow symlinks outside root.
- [x] Root path operations still work for listing and valid child operations.
- [x] Nonexistent normal paths still return the existing not-found or creatable behavior as appropriate.
- [x] Upload/create-directory/move destination parent creation happens only after existing parent components are no-follow validated.
- [x] Directory listing skips symlink entries consistently for default, name, and modified sorts.
- [x] Targeted Gradle tests for `LocalFileSystemAdapterTest` pass.
- [x] Feasible broader backend tests for affected services/controllers pass.
- [x] Security scan of branch diff against `main` finds no new issue in the change.

## Implementation Checklist

- [x] Update `LocalFileSystemAdapter` root initialization and confinement helpers.
- [x] Replace operation-specific `Files.exists`, `Files.isDirectory`, `Files.size`, `Files.readAttributes`, and sort metadata calls with confined/no-follow variants.
- [x] Add symlink regression tests in `LocalFileSystemAdapterTest`.
- [x] Add normal-path regression tests proving nonexistent creatable parents still work for save/create-directory/move.
- [x] Add sorted-list tests proving symlink entries are skipped for name and modified sort paths.
- [x] Run targeted adapter tests.
- [x] Run affected backend file service/controller tests where feasible.
- [x] Run Codex Security diff scan against `main`.
- [x] Add compound solution documentation under `docs/solutions/security-issues/`.
- [x] Commit plan, implementation, tests, scan artifacts reference, and solution doc.

## Risks and Mitigations

- **TOCTOU race**: Java `Files` pre-checks can become stale before the later operation. `SecureDirectoryStream` is strongest but larger in scope. This fix rejects symlinks and uses no-follow checks to close the validated finding; residual race risk should be documented.
- **Platform symlink support**: Some environments may restrict symlink creation in tests. Use JUnit assumptions or clear test setup failures if symlinks are unavailable.
- **Root symlink deployments**: If `app.storage.root` itself is configured as a symlink, canonicalizing the root will permit the real configured target but still prevent escapes below it.
- **Existing symlink data**: Users with symlinks inside storage will no longer be able to traverse them through the NAS API. This is intended for confinement.
- **Exception compatibility**: Tightening symlink behavior may change some edge-case errors from not-found to security-denied. Tests should lock down only the security-relevant behavior unless a public API contract already requires a specific exception.

## Sources and References

- Security report: `/tmp/codex-security-scans/nas/644d83ed9108_20260508T122700Z/report.md`
- Adapter: `backend/src/main/java/com/manas/backend/context/file/infrastructure/fs/LocalFileSystemAdapter.java`
- Existing tests: `backend/src/test/java/com/manas/backend/context/file/infrastructure/fs/LocalFileSystemAdapterTest.java`
- Port contract: `backend/src/main/java/com/manas/backend/context/file/application/port/out/FileStoragePort.java`
- Java NIO `Files`: https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/nio/file/Files.html
- Java NIO `Path#toRealPath`: https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/nio/file/Path.html#toRealPath(java.nio.file.LinkOption...)
- Java NIO `LinkOption.NOFOLLOW_LINKS`: https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/nio/file/LinkOption.html
- Java NIO `SecureDirectoryStream`: https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/nio/file/SecureDirectoryStream.html
