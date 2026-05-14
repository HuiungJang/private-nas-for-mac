---
module: Network Security
date: 2026-05-08
problem_type: security_issue
component: authentication
symptoms:
  - "Client-supplied X-Forwarded-For could be treated as the allowlist client IP"
  - "Settings lockout guard parsed raw X-Forwarded-For separately from request enforcement"
root_cause: missing_validation
resolution_type: code_fix
severity: medium
tags: [trusted-proxy, x-forwarded-for, ip-allowlist, spring-security, nginx]
---

# Trusted Proxy XFF Client IP Hardening

## Problem

`ClientIpResolver` trusted the leftmost `X-Forwarded-For` value whenever the immediate peer matched
`TRUSTED_PROXY_SUBNETS`. The nginx proxy configs used `$proxy_add_x_forwarded_for`, which appends
the proxy address while preserving any inbound client-supplied XFF. That combination let a client
place an allowed IP at the left side of the header and influence the backend IP allowlist.

`SystemSettingsController` had a related parity issue: the IP access self-lockout guard parsed raw
XFF itself instead of using the same resolver as `IpEnforcementFilter`.

## Root Cause

Forwarded headers cross a trust boundary. Appending to inbound XFF keeps untrusted client input in
the same chain as proxy-added data. Reading the first value treats the least trustworthy hop as the
most authoritative one.

Duplicating IP extraction in the settings controller created a second policy path that could drift
from runtime enforcement.

## Solution

- Configure controlled nginx proxies to set `X-Forwarded-For` to `$remote_addr`, clearing inbound
  XFF at the proxy boundary.
- In the backend, trust XFF only when `request.getRemoteAddr()` is a configured trusted proxy.
- Parse all XFF header values from right to left, skipping configured trusted proxy hops and
  returning the first valid untrusted IP literal.
- Treat blank values as absent and fail closed to `remoteAddr` on malformed nonblank values in the
  trusted chain.
- Inject `ClientIpResolver` into `SystemSettingsController` so the lockout guard uses the same
  resolved IP as `IpEnforcementFilter`.

## Verification

- `./gradlew test --tests "com.manas.backend.common.security.ClientIpResolverTest" --tests "com.manas.backend.context.system.infrastructure.web.SystemSettingsControllerTest" --tests "com.manas.backend.context.auth.infrastructure.security.IpEnforcementFilterTest" --tests "com.manas.backend.context.system.application.service.SystemSettingsServiceTest"`
- Textual nginx validation confirmed there are no remaining `$proxy_add_x_forwarded_for` uses in
  `frontend/nginx.conf` or `vpn-proxy/nginx.conf`, and all three XFF proxy headers use
  `$remote_addr`.
- Diff-focused security scan found no introduced findings:
  `/tmp/codex-security-scans/nas/19f0072870ff05dd8b16975933fc3a8a77916e72_20260508T140400Z/report.md`

## Prevention

- Do not use XFF for authorization unless the direct peer is a trusted proxy.
- Clear or replace inbound forwarding headers at the first controlled reverse proxy.
- Use one shared client IP resolver for enforcement, audit, and lockout checks.
- Keep `TRUSTED_PROXY_SUBNETS` narrow. Broad ranges such as `0.0.0.0/0` and `::/0` remove the
  distinction between trusted and untrusted hops.
