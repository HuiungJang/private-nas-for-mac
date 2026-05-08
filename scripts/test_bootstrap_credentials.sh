#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

assert_success() {
  local message="$1"
  shift
  "$@" >/dev/null 2>&1 || fail "$message"
}

assert_failure() {
  local message="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    fail "$message"
  fi
}

PRIVATE_NAS_TEST_SOURCE_ONLY=1 source "$REPO_ROOT/start.sh"

strong_default="0123456789abcdef"
resolved=""

resolve_operator_password_value "test password" "" "$strong_default" resolved
[[ "$resolved" == "$strong_default" ]] || fail "empty input should resolve to generated suggestion"

assert_failure "admin123 must be rejected" validate_operator_password "test password" "admin123"
assert_failure "change_me_now must be rejected" validate_operator_password "test password" "change_me_now"
assert_failure "placeholder must be rejected" validate_operator_password "test password" "replace_with_generated_bootstrap_password"
assert_failure "short input must be rejected" validate_operator_password "test password" "Short123"
assert_success "strong generated-style input should pass" validate_operator_password "test password" "$strong_default"

generated="$(generate_operator_password)"
[[ "${#generated}" -ge "$MIN_OPERATOR_PASSWORD_LENGTH" ]] || fail "generated password should meet minimum length"
validate_operator_password "generated password" "$generated" >/dev/null

assert_failure "prompt should fail closed without an interactive terminal" \
  prompt_operator_password "VPN Admin Password" "$strong_default" resolved </dev/null

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

cat > "$tmpdir/.env" <<'ENV'
WG_HOST=localhost
WG_EASY_VERSION=15
WG_PASSWORD_HASH=$$2a$$10$$abcdefghijklmnopqrstuvwxyzABCDEFGHijklmno
HOST_VOLUMES_PATH=/Volumes
NAS_USER=nas_user
NAS_PASSWORD=change_db_password
NAS_DB=nas_db
APP_SECURITY_BOOTSTRAP_ADMIN_PASSWORD=change_me_now
JWT_SECRET=MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=
TRUSTED_PROXY_SUBNETS=127.0.0.1/32,::1/128
FRONTEND_BIND_ADDRESS=127.0.0.1
ENV

if (cd "$tmpdir" && preflight_security_checks) >/dev/null 2>&1; then
  fail "preflight should reject weak existing bootstrap admin password"
fi

sed -i.bak 's/change_me_now/0123456789abcdef/' "$tmpdir/.env"
(cd "$tmpdir" && preflight_security_checks) >/dev/null 2>&1

PRIVATE_NAS_TEST_SOURCE_ONLY=1 source "$REPO_ROOT/bin/private-nas"
assert_failure "private-nas should reject admin123" validate_operator_password "VPN Admin Password" "admin123"
assert_success "private-nas should accept generated-style password" validate_operator_password "VPN Admin Password" "$strong_default"

initializer="$REPO_ROOT/backend/src/main/java/com/manas/backend/context/auth/infrastructure/config/DataInitializer.java"
grep -q "Password change required on first login" "$initializer" || fail "bootstrap admin must-change-password log should remain"
awk '/new UserEntity\(/,/\);/' "$initializer" | grep -q "true" || fail "bootstrap admin constructor should preserve mustChangePassword=true"

echo "bootstrap credential tests passed"
