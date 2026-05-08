---
title: "fix: trusted proxy X-Forwarded-For handling"
type: fix
status: completed
date: 2026-05-08
source: "/tmp/codex-security-scans/nas/644d83ed9108_20260508T122700Z/report.md"
finding: "NAS-SEC-003"
---

# fix: trusted proxy X-Forwarded-For handling

## Problem

NAS-SEC-003 reports that `ClientIpResolver` accepts the first `X-Forwarded-For` value whenever
the immediate peer is configured as a trusted proxy. The repository nginx configs use
`$proxy_add_x_forwarded_for`, which preserves any inbound client-supplied XFF before appending the
proxy address. A client can therefore send a spoofed allowed IP as the first XFF value and bypass
the backend IP allowlist when `TRUSTED_PROXY_SUBNETS` includes the proxy.

The related suppressed CAND-004 notes that `SystemSettingsController` uses its own raw XFF parsing
for the IP access lockout guard. That code should use the same trusted resolver so the lockout check
uses the same client identity as runtime IP enforcement.

## Scope

- `backend/src/main/java/com/manas/backend/common/security/ClientIpResolver.java`
- `backend/src/main/java/com/manas/backend/context/system/infrastructure/web/SystemSettingsController.java`
- `frontend/nginx.conf`
- `vpn-proxy/nginx.conf`
- Backend unit/controller tests for the resolver, IP enforcement, and settings lockout path
- Textual nginx config validation where feasible

Out of scope:

- Storage, JWT, deployment credential, and setup script security findings
- Broad changes to authentication or settings persistence
- Replacing the app's custom IP allowlist model with a framework-level remote IP valve

## Research Notes

Local repository research:

- The app is Spring Boot 4 with Spring Security and a custom `OncePerRequestFilter`
  (`IpEnforcementFilter`) that delegates client identity to `ClientIpResolver`.
- `SystemSettingsService.updateIpAccess` prevents self-lockout by checking
  `UpdateIpAccessCommand.currentUserIp` against the proposed subnet list.
- `SystemSettingsController` currently builds `currentUserIp` by splitting raw XFF, creating parity
  risk with `IpEnforcementFilter`.
- No existing `docs/solutions/` directory or `critical-patterns.md` file exists in this worktree.

External references checked:

- MDN X-Forwarded-For guidance says security decisions should use only addresses added by trusted
  proxies and describes trusted-proxy-list selection from the right side of the list.
  Reference: https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/X-Forwarded-For
- Spring Framework forwarded-header docs warn that applications cannot know whether forwarded
  headers came from a proxy or a malicious client and recommend removing untrusted forwarded headers
  at the trust boundary.
  Reference: https://docs.spring.io/spring-framework/reference/web/webmvc/filters.html
- NGINX official docs define `$proxy_add_x_forwarded_for` as the client request XFF with
  `$remote_addr` appended, which explains why it preserves spoofed inbound XFF.
  Reference: https://nginx.org/en/docs/http/ngx_http_proxy_module.html

## Proposed Solution

1. Harden nginx proxy config so first-party proxies do not append untrusted inbound XFF.
2. Replace `ClientIpResolver`'s leftmost-XFF behavior with a trusted-proxy-list algorithm.
3. Update `SystemSettingsController` to inject and use `ClientIpResolver`.
4. Add regression tests for spoofed XFF, malformed/blank headers, IPv4/IPv6, multiple proxies, and
   settings lockout parity.
5. Run targeted tests plus nginx config textual validation if local nginx is available.
6. Run a diff-scoped Codex Security scan against current main HEAD `19f0072`.
7. Document the solved pattern in exactly one `docs/solutions/security-issues/` file.

## Deepened Algorithm Details

NGINX trust-boundary behavior:

- In `frontend/nginx.conf` and `vpn-proxy/nginx.conf`, set `X-Forwarded-For` to `$remote_addr`
  instead of `$proxy_add_x_forwarded_for`. This clears any inbound client-supplied XFF at the first
  controlled proxy and forwards the direct peer seen by nginx.
- Keep `X-Real-IP $remote_addr` aligned with XFF for consistency.
- Do not change unrelated proxy headers or deployment scripts.

Backend resolver behavior:

- Read `remoteAddr` first. If it is blank, return it as-is because there is no trustworthy fallback
  in the servlet request.
- If `remoteAddr` is not in `security.network.trusted-proxies`, ignore all forwarded headers and
  return `remoteAddr`.
- If `remoteAddr` is trusted and XFF is blank or absent, return `remoteAddr`.
- Build the forwarded chain from every `X-Forwarded-For` header value, preserving header order and
  splitting each value on commas.
- Trim each token. Empty tokens are ignored for selection but cause no exception.
- Validate candidate tokens as IP literals using JDK address parsing before using them. If a
  malformed nonblank token appears while walking inward from the trusted side, fail closed to
  `remoteAddr` rather than continuing leftward to a potentially spoofed value.
- Walk the valid token list from right to left. Skip addresses that are in the configured trusted
  proxy CIDRs. Return the first valid address that is not trusted.
- If every valid XFF token is trusted or every token is malformed/blank, return `remoteAddr`.
- Support IPv4 and IPv6 literals through the same parser and Spring `IpAddressMatcher` matching.
- Support multiple trusted proxies by relying on CIDR matching rather than a fixed proxy count.
- Keep broad trusted-proxy warnings for `0.0.0.0/0` and `::/0`; the algorithm cannot make those
  configurations safe because all addresses become trusted.

Controller lockout parity:

- Inject `ClientIpResolver` into `SystemSettingsController`.
- Remove the controller-local raw `X-Forwarded-For` parsing helper.
- Pass `clientIpResolver.resolve(servletRequest)` into `UpdateIpAccessCommand`.
- Add a controller test that supplies a spoofed XFF value and verifies the command receives the
  resolver result, not the raw leftmost XFF value.

Test matrix:

- Trusted immediate proxy with `X-Forwarded-For: attacker-allowed, real-client` resolves to
  `real-client` if `real-client` is the first untrusted hop from the right.
- Untrusted immediate peer with any XFF resolves to `remoteAddr`.
- Multiple trusted proxies: with XFF `client, proxy-a, proxy-b` and remote proxy-c trusted, skip
  proxy-b/proxy-a and return client.
- IPv6 client and IPv6 trusted proxy CIDRs resolve correctly.
- Blank XFF and empty elements fall back to the nearest trustworthy value. Malformed nonblank tokens
  in the trusted chain fail closed to `remoteAddr` without returning attacker-controlled junk.

## Acceptance Criteria

- [x] NGINX proxy configs replace inbound XFF with a trusted value, or otherwise clear inbound XFF.
- [x] `ClientIpResolver` ignores XFF unless the immediate `remoteAddr` is trusted.
- [x] When `remoteAddr` is trusted, `ClientIpResolver` parses the full XFF chain from right to left
      and returns the first untrusted valid address.
- [x] Blank, malformed, or empty XFF elements do not produce spoofed client IPs.
- [x] IPv4, IPv6, and multiple trusted proxy hops are covered by tests.
- [x] Untrusted `remoteAddr` falls back to `request.getRemoteAddr()` even if XFF is present.
- [x] `SystemSettingsController` lockout guard uses `ClientIpResolver`, not raw XFF.
- [x] Client IP behavior used by `IpEnforcementFilter` and settings lockout is consistent.
- [x] Related backend tests pass.
- [x] NGINX config textual validation is run if feasible.
- [x] Diff-scoped Codex Security scan is completed and any introduced issues are fixed or explicitly
      ruled out.
- [x] One compound solution doc is created under `docs/solutions/security-issues/`.

## Implementation Tasks

- [x] Inspect existing resolver, filter, settings controller, nginx configs, and tests.
- [x] Deepen this plan with algorithm details and edge cases.
- [x] Update nginx XFF forwarding.
- [x] Implement trusted-proxy right-to-left resolver.
- [x] Wire resolver into `SystemSettingsController`.
- [x] Update and add resolver/controller/filter tests.
- [x] Run targeted backend tests.
- [x] Run nginx config textual validation if feasible.
- [x] Run Codex Security diff scan against main.
- [x] Address scan findings introduced by this branch.
- [x] Create compound solution doc.
- [x] Commit meaningful units and push `codex/nas-sec-003-trusted-proxy-xff`.

## Operational Validation

After deployment, validate that:

- Requests through configured frontend or VPN proxies log the expected resolved client IP.
- Requests with an attacker-supplied leftmost XFF do not pass the IP allowlist unless the resolved
  trusted algorithm result is itself allowed.
- Admin IP access updates use the same resolved IP that `IpEnforcementFilter` would enforce.
- Operators avoid broad `TRUSTED_PROXY_SUBNETS` values such as `0.0.0.0/0` and `::/0`.
