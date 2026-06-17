---
module: Authentication
date: 2026-05-08
problem_type: security_issue
component: authentication
symptoms:
  - "Demoted admin users could keep ROLE_ADMIN until JWT expiry"
  - "Method-security checks evaluated stale JWT role claims"
root_cause: logic_error
resolution_type: code_fix
severity: medium
tags: [jwt, authorization, role-revocation, spring-security]
---

# Troubleshooting: JWT Role Revocation Uses Stale Token Claims

## Problem

JWTs included role claims, and `JwtAuthenticationFilter` used those token roles when present. If an admin was demoted in the database, an existing token containing `ADMIN` could still produce `ROLE_ADMIN` until the token expired.

## Environment

- Module: Authentication
- Affected Component: Spring Security JWT authentication filter
- Date: 2026-05-08

## Symptoms

- A token issued while the user was an admin could still satisfy `hasRole('ADMIN')` after persisted roles changed.
- The filter already loaded the current persisted user and checked `active`, but role authority construction still preferred JWT claims.

## What Didn't Work

**Relying on JWT expiration:** Waiting for access-token expiry leaves a privilege-revocation window.

**Keeping token roles as the authority source:** Signed token claims prove integrity, but roles are mutable authorization state and can become stale after user-management changes.

## Solution

Build Spring Security authorities from the current persisted domain user after validating the token subject and confirming the account is active.

```java
// Before:
Set<Role> tokenRoles = tokenProvider.getRolesFromToken(jwt);
Set<Role> effectiveRoles = tokenRoles.isEmpty() ? domainUser.roles() : tokenRoles;

List<SimpleGrantedAuthority> authorities = effectiveRoles.stream()
        .map(role -> new SimpleGrantedAuthority("ROLE_" + role.name()))
        .toList();

// After:
List<SimpleGrantedAuthority> authorities = domainUser.roles().stream()
        .map(role -> new SimpleGrantedAuthority("ROLE_" + role.name()))
        .toList();
```

Regression tests should cover demoted users, inactive users, empty token roles, stale elevated token roles, normal current-role authentication, and method-security behavior.

## Why This Works

`JwtAuthenticationFilter` already crosses the authoritative persistence boundary by loading `domainUser` on each authenticated request. Using `domainUser.roles()` makes role revocation effective on the next request, while token validation continues to prove token integrity and identify the username. Spring Security `hasRole('ADMIN')` then evaluates the current persisted authorities instead of stale token claims.

## Prevention

- Treat JWT claims as stale for mutable authorization state unless there is explicit role versioning or token revocation.
- When a filter loads the current user anyway, use that loaded user as the authority source.
- Test authorization changes with old tokens, not only newly issued tokens.
- Include method-security assertions when fixing authority construction bugs.

## Related Issues

No related issues documented yet.
