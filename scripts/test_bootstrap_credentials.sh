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
stub_dir="$tmpdir/stubs"

make_hash_stubs() {
  mkdir -p "$stub_dir"

  cat > "$stub_dir/curl" <<'SH'
#!/usr/bin/env bash
printf '%s\n' '203.0.113.10'
SH

  cat > "$stub_dir/docker" <<'SH'
#!/usr/bin/env bash
if [[ "${1:-}" == "run" ]]; then
  printf '%s\n' "$*" > "$DOCKER_ARGS_FILE"
  dd bs=1 of="$DOCKER_STDIN_FILE" 2>/dev/null
  printf '%s\n' '$2b$10$privateNasBootstrapHash'
  exit 0
fi
if [[ "${1:-}" == "compose" && "${2:-}" == "version" ]]; then
  exit 0
fi
exit 0
SH

  chmod +x "$stub_dir/curl" "$stub_dir/docker"
}

assert_password_sent_over_stdin_only() {
  local password="$1"
  local args_file="$2"
  local stdin_file="$3"

  [[ -f "$args_file" ]] || fail "docker argv was not recorded"
  [[ -f "$stdin_file" ]] || fail "docker stdin was not recorded"

  if grep -Fq "$password" "$args_file"; then
    fail "raw VPN password leaked into docker arguments"
  fi

  grep -Fq -- "run --rm -i --entrypoint node ghcr.io/wg-easy/wg-easy:15" "$args_file" ||
    fail "docker arguments did not use the stdin-based wg-easy hash helper"

  [[ "$(cat "$stdin_file")" == "$password" ]] || fail "VPN password was not sent over docker stdin"
}

source_has_no_password_argv_hashing() {
  if command -v rg >/dev/null 2>&1; then
    rg -n 'process\.argv|docker run --rm --entrypoint node ghcr\.io/wg-easy/wg-easy' \
      "$REPO_ROOT/start.sh" \
      "$REPO_ROOT/bin/private-nas" \
      "$REPO_ROOT/scripts/lib/wgeasy.sh" >/dev/null && \
      fail "password hash generation still uses process argv"
    return 0
  fi

  if grep -E -n 'process\.argv|docker run --rm --entrypoint node ghcr\.io/wg-easy/wg-easy' \
    "$REPO_ROOT/start.sh" \
    "$REPO_ROOT/bin/private-nas" \
    "$REPO_ROOT/scripts/lib/wgeasy.sh" >/dev/null; then
    fail "password hash generation still uses process argv"
  fi
}

start_setup_hash_uses_stdin() {
  local workdir="$tmpdir/start-setup"
  local docker_args="$tmpdir/start-setup.docker.args"
  local docker_stdin="$tmpdir/start-setup.docker.stdin"
  local test_password="vpn-password-strong-12345"
  local jwt_secret

  mkdir -p "$workdir"
  jwt_secret="$(printf '%s' '0123456789abcdef0123456789abcdef' | openssl base64 -A)"

  (
    cd "$workdir"
    export PATH="$stub_dir:$PATH"
    export DOCKER_ARGS_FILE="$docker_args"
    export DOCKER_STDIN_FILE="$docker_stdin"
    export PRIVATE_NAS_TEST_SOURCE_ONLY=1
    export START_TEST_PASSWORD="$test_password"
    source "$REPO_ROOT/start.sh"

    prompt_operator_password() {
      local result_var="$3"
      printf -v "$result_var" '%s' "$START_TEST_PASSWORD"
    }

    ensure_env_file <<INPUT
vpn.example.test
15
/Volumes
nas_user
change_db_password
nas_db
127.0.0.1
$jwt_secret
INPUT
  ) >/dev/null

  assert_password_sent_over_stdin_only "$test_password" "$docker_args" "$docker_stdin"
}

private_nas_setup_hash_uses_stdin() {
  local home="$tmpdir/private-nas-home"
  local docker_args="$tmpdir/private-nas-setup.docker.args"
  local docker_stdin="$tmpdir/private-nas-setup.docker.stdin"
  local test_password="vpn-password-strong-67890"

  mkdir -p "$home"

  (
    export HOME="$home"
    export PATH="$stub_dir:$PATH"
    export DOCKER_ARGS_FILE="$docker_args"
    export DOCKER_STDIN_FILE="$docker_stdin"
    export PRIVATE_NAS_TEST_SOURCE_ONLY=1
    export PRIVATE_NAS_TEST_PASSWORD="$test_password"
    source "$REPO_ROOT/bin/private-nas"

    prompt_operator_password() {
      local result_var="$3"
      printf -v "$result_var" '%s' "$PRIVATE_NAS_TEST_PASSWORD"
    }

    setup <<INPUT
vpn.example.test
15
/Volumes
INPUT
  ) >/dev/null

  assert_password_sent_over_stdin_only "$test_password" "$docker_args" "$docker_stdin"
}

make_hash_stubs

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

start_setup_hash_uses_stdin
private_nas_setup_hash_uses_stdin
source_has_no_password_argv_hashing

initializer="$REPO_ROOT/backend/src/main/java/com/manas/backend/context/auth/infrastructure/config/DataInitializer.java"
grep -q "Password change required on first login" "$initializer" || fail "bootstrap admin must-change-password log should remain"
awk '/new UserEntity\(/,/\);/' "$initializer" | grep -q "true" || fail "bootstrap admin constructor should preserve mustChangePassword=true"

echo "bootstrap credential tests passed"
