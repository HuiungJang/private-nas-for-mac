---
module: File Storage
date: 2026-05-08
problem_type: security_issue
component: service_object
symptoms:
  - "Storage paths passed lexical root checks but followed symlinks outside the NAS root"
  - "Read and write operations could reach host files through symlinked files or parent directories"
  - "Directory listing and upload-status helpers could follow symlink metadata"
root_cause: missing_validation
resolution_type: code_fix
severity: high
tags: [file-storage, symlink, path-traversal, nofollow-links, java-nio]
---

# Storage Root Symlink Confinement

## Problem

`LocalFileSystemAdapter` used lexical normalization plus `startsWith(rootPath)` to block direct `../` traversal. That blocked simple path traversal, but Java filesystem operations follow symbolic links by default. A symlink inside the storage root could pass the lexical check and then route reads, writes, list metadata, moves, deletes, or upload-status checks outside the configured NAS root.

## Root Cause

The adapter treated a normalized path under the root as confined without validating the real filesystem components. Existing symlinked files and symlinked parent directories were not rejected before later `Files.*` operations.

## Solution

Keep confinement centralized in the filesystem adapter and reject symlinks as storage namespace components.

The fix uses three separate concepts:

- lexical target resolution keeps client paths root-relative and rejects direct traversal;
- existing target resolution validates every existing component with `LinkOption.NOFOLLOW_LINKS`;
- creatable target resolution validates existing parent components before upload, move destination, or directory creation.

For file content operations, uploads use `CREATE_NEW` with `NOFOLLOW_LINKS`, and downloads open the byte channel with `NOFOLLOW_LINKS`. Directory listing reads child metadata with no-follow attributes and skips symlink entries instead of exposing their outside targets.

## Tests To Keep

Regression tests should cover:

- symlinked file retrieval;
- retrieval through a symlinked parent;
- save/create-directory through a symlinked parent;
- save over a symlink leaf;
- listing a symlinked directory;
- listing a directory that contains symlink entries for all sort modes;
- moving symlinked sources and moving into symlinked destination parents;
- deleting symlink targets and deleting through symlinked parents;
- `exists` and `getFileSize` on symlinks;
- normal root, missing-path, upload, create-directory, and move behavior.

## Prevention Guidance

Do not rely on `Path.normalize()` plus `startsWith(root)` as the only filesystem boundary. That pattern is lexical and does not account for symlinks. For storage code, use no-follow metadata checks before deciding a path is safe, and distinguish existing targets from creatable targets because uploads and directory creation need to validate the nearest existing parent before the leaf exists.

For stronger future hardening against same-host filesystem races, evaluate `SecureDirectoryStream` or directory-relative operations where the deployment filesystem supports them.

## Verification

- `./gradlew test --tests "com.manas.backend.context.file.infrastructure.fs.LocalFileSystemAdapterTest"` passed.
- `./gradlew test --tests "com.manas.backend.context.file.*"` passed.
- Diff-focused Codex Security scan found no new reportable issue in the fix branch.
