#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/nas-secret-validation.XXXXXX")"
STUB_DIR="$TMP_ROOT/stubs"

trap 'rm -rf "$TMP_ROOT"' EXIT

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

mode_of() {
  stat -f "%Lp" "$1" 2>/dev/null || stat -c "%a" "$1"
}

assert_mode() {
  local path="$1"
  local expected="$2"
  local actual

  actual="$(mode_of "$path")"
  [[ "$actual" == "$expected" ]] || fail "$path mode was $actual, expected $expected"
}

assert_no_secret_output() {
  local output="$1"

  case "$output" in
    *"db-password"*|*"bootstrap-password"*|*"vpn-password"*|*"0123456789abcdef0123456789abcdef"*)
      fail "validation command echoed secret test material"
      ;;
  esac
}

make_stubs() {
  mkdir -p "$STUB_DIR"

  cat > "$STUB_DIR/curl" <<'SH'
#!/usr/bin/env bash
printf '%s\n' '203.0.113.10'
SH

  cat > "$STUB_DIR/docker" <<'SH'
#!/usr/bin/env bash
if [[ "${1:-}" == "run" ]]; then
  printf '%s\n' '$2b$10$privateNasValidationHash'
  exit 0
fi
exit 0
SH

  chmod +x "$STUB_DIR/curl" "$STUB_DIR/docker"
}

start_creates_private_env_file() {
  local workdir="$TMP_ROOT/start-create"
  local output

  mkdir -p "$workdir"
  output="$(
    cd "$workdir"
    export PATH="$STUB_DIR:$PATH"
    export PRIVATE_NAS_SKIP_MAIN=1
    source "$REPO_ROOT/start.sh"
    umask 022
    jwt_secret="$(printf '%s' '0123456789abcdef0123456789abcdef' | openssl base64 -A)"
    ensure_env_file <<INPUT
vpn.example.test
15
vpn-password
/Volumes
nas_user
db-password
nas_db
127.0.0.1
bootstrap-password
$jwt_secret
INPUT
  )"

  assert_no_secret_output "$output"
  assert_mode "$workdir/.env" "600"
}

start_tightens_existing_env_file() {
  local workdir="$TMP_ROOT/start-existing"

  mkdir -p "$workdir"
  printf '%s\n' 'JWT_SECRET=placeholder' > "$workdir/.env"
  chmod 644 "$workdir/.env"

  (
    cd "$workdir"
    export PATH="$STUB_DIR:$PATH"
    export PRIVATE_NAS_SKIP_MAIN=1
    source "$REPO_ROOT/start.sh"
    ensure_env_file
  )

  assert_mode "$workdir/.env" "600"
}

start_rejects_symlink_env_file() {
  local workdir="$TMP_ROOT/start-symlink"

  mkdir -p "$workdir"
  printf '%s\n' 'do-not-clobber' > "$workdir/victim"
  ln -s victim "$workdir/.env"

  (
    cd "$workdir"
    export PATH="$STUB_DIR:$PATH"
    export PRIVATE_NAS_SKIP_MAIN=1
    source "$REPO_ROOT/start.sh"
    if ensure_env_file >/dev/null 2>&1; then
      exit 1
    fi
  ) || fail "start.sh accepted symlinked .env"

  [[ "$(cat "$workdir/victim")" == "do-not-clobber" ]] || fail "start.sh clobbered symlink target"
}

start_cleans_jwt_temp_files() {
  local workdir="$TMP_ROOT/start-jwt"
  local jwt_tmp="$TMP_ROOT/jwt-tmp"

  mkdir -p "$workdir" "$jwt_tmp"

  (
    cd "$workdir"
    export TMPDIR="$jwt_tmp"
    export PRIVATE_NAS_SKIP_MAIN=1
    source "$REPO_ROOT/start.sh"
    jwt_secret="$(printf '%s' '0123456789abcdef0123456789abcdef' | openssl base64 -A)"
    validate_jwt_secret "$jwt_secret"
    if validate_jwt_secret "not-base64" >/dev/null 2>&1; then
      exit 1
    fi
  )

  [[ "$(find "$jwt_tmp" -mindepth 1 | wc -l | tr -d ' ')" == "0" ]] || fail "JWT temp files were not cleaned up"
}

private_nas_creates_private_config() {
  local home="$TMP_ROOT/private-home-create"
  local output

  mkdir -p "$home"
  output="$(
    export HOME="$home"
    export PATH="$STUB_DIR:$PATH"
    export PRIVATE_NAS_SKIP_MAIN=1
    source "$REPO_ROOT/bin/private-nas"
    umask 022
    setup <<INPUT
vpn.example.test
vpn-password
/Volumes
INPUT
  )"

  assert_no_secret_output "$output"
  assert_mode "$home/.config/private-nas" "700"
  assert_mode "$home/.config/private-nas/.env" "600"
}

private_nas_tightens_existing_config() {
  local home="$TMP_ROOT/private-home-existing"
  local config_dir="$home/.config/private-nas"

  mkdir -p "$config_dir"
  chmod 755 "$config_dir"
  printf '%s\n' 'WG_HOST=existing.example.test' > "$config_dir/.env"
  chmod 644 "$config_dir/.env"

  (
    export HOME="$home"
    export PATH="$STUB_DIR:$PATH"
    export PRIVATE_NAS_SKIP_MAIN=1
    source "$REPO_ROOT/bin/private-nas"
    setup <<INPUT
n
INPUT
  )

  assert_mode "$config_dir" "700"
  assert_mode "$config_dir/.env" "600"
}

private_nas_rejects_symlink_env_file() {
  local home="$TMP_ROOT/private-home-symlink"
  local config_dir="$home/.config/private-nas"

  mkdir -p "$config_dir"
  printf '%s\n' 'do-not-clobber' > "$config_dir/victim"
  ln -s victim "$config_dir/.env"

  (
    export HOME="$home"
    export PATH="$STUB_DIR:$PATH"
    export PRIVATE_NAS_SKIP_MAIN=1
    source "$REPO_ROOT/bin/private-nas"
    if setup >/dev/null 2>&1; then
      exit 1
    fi
  ) || fail "bin/private-nas accepted symlinked .env"

  [[ "$(cat "$config_dir/victim")" == "do-not-clobber" ]] || fail "bin/private-nas clobbered symlink target"
}

source_has_no_predictable_jwt_tmp_path() {
  if command -v rg >/dev/null 2>&1; then
    rg -n '/tmp/nas_jwt_secret\.bin' "$REPO_ROOT/start.sh" "$REPO_ROOT/bin/private-nas" >/dev/null && \
      fail "predictable JWT temp path is still present"
    return 0
  fi

  if grep -n '/tmp/nas_jwt_secret\.bin' "$REPO_ROOT/start.sh" "$REPO_ROOT/bin/private-nas" >/dev/null; then
    fail "predictable JWT temp path is still present"
  fi
}

make_stubs
start_creates_private_env_file
start_tightens_existing_env_file
start_rejects_symlink_env_file
start_cleans_jwt_temp_files
private_nas_creates_private_config
private_nas_tightens_existing_config
private_nas_rejects_symlink_env_file
source_has_no_predictable_jwt_tmp_path

echo "Secret file handling validation passed."
