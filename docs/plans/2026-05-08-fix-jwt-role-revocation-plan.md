---
title: Fix JWT Role Revocation
type: fix
status: active
date: 2026-05-08
---

# Fix JWT Role Revocation

## Scope

Fix NAS-SEC-002: `JwtAuthenticationFilter` currently lets JWT `roles` claims preserve revoked admin privileges until token expiry. Scope is backend auth/JWT role authority construction and focused tests only. File storage and deployment scripts are out of scope.

Pipeline mode is approved. This plan uses bounded local research only.

## workflows-plan

### Local Context

- `JwtAuthenticationFilter` validates the token, loads the persisted user, checks `active`, and builds the Spring Security `Authentication`.
- The vulnerable behavior is choosing token roles when the `roles` claim is present instead of using `domainUser.roles()`.
- `JwtTokenProvider` can keep emitting and parsing roles for compatibility; request-time authorization should not trust those claims for mutable roles.
- Spring Security method security uses authorities from the current `Authentication`; `hasRole('ADMIN')` expects `ROLE_ADMIN`.

### Proposed Fix

Build `SimpleGrantedAuthority` values from the current persisted `domainUser.roles()` after the active-user check. Do not use JWT role claims to construct request authorities.

## deepen-plan Targeted Insights

| Edge case | Expected behavior |
| --- | --- |
| Demoted user | Token with `ADMIN`, persisted `USER` only -> authenticated as `ROLE_USER` only |
| Active false user | Valid token and roles -> no authentication installed |
| Empty token roles | Persisted roles still authorize the request |
| Stale elevated roles | Token `ADMIN` cannot satisfy admin method-security after persisted demotion |
| Normal login | Valid token plus unchanged persisted roles still authenticates |
| Method security | `hasRole` decisions follow persisted authorities only |

## workflows-work Checklist

- [x] Update `JwtAuthenticationFilter` to build authorities from `domainUser.roles()`.
- [x] Add focused `JwtAuthenticationFilterTest` coverage for the edge cases above.
- [x] Run targeted backend auth/JWT/security tests.
- [x] Run a diff-focused Codex Security scan against `main` and save an artifact.
- [x] Write exactly one compound doc under `docs/solutions/security-issues/`.
- [x] Commit and push `codex/nas-sec-002-jwt-role-revocation`.

## Acceptance Criteria

- [x] Stale JWT role claims no longer grant revoked admin authority.
- [x] Inactive users remain unauthenticated.
- [x] Tokens with empty roles still work when the persisted user has roles.
- [x] Normal current-role authentication still works.
- [x] Targeted tests pass.
- [x] Security scan reports no introduced finding, or introduced findings are fixed.

## References

- Finding report: `/tmp/codex-security-scans/nas/644d83ed9108_20260508T122700Z/report.md`
- Filter: `backend/src/main/java/com/manas/backend/context/auth/infrastructure/jwt/JwtAuthenticationFilter.java`
- Token provider: `backend/src/main/java/com/manas/backend/context/auth/infrastructure/jwt/JwtTokenProvider.java`
- Principal: `backend/src/main/java/com/manas/backend/context/auth/infrastructure/security/AuthenticatedUserPrincipal.java`
