#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." >/dev/null 2>&1 && pwd)"

# shellcheck source=scripts/lib/wgeasy.sh
source "$REPO_ROOT/scripts/lib/wgeasy.sh"

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

assert_valid_version() {
  wgeasy_validate_version "$1" >/dev/null 2>&1 || fail "expected valid version: $1"
}

assert_invalid_version() {
  if wgeasy_validate_version "$1" >/dev/null 2>&1; then
    fail "expected invalid version: $1"
  fi
}

assert_valid_version "15"
assert_valid_version "v15.0.0"
assert_valid_version "release_2026-05"
assert_valid_version "15@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

assert_invalid_version ""
assert_invalid_version "15 latest"
assert_invalid_version "15;docker"
assert_invalid_version "ghcr.io/wg-easy/wg-easy:15"
assert_invalid_version "15@sha256:short"
assert_invalid_version "@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

image_ref=$(wgeasy_image_ref "15@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")
expected_ref="ghcr.io/wg-easy/wg-easy:15@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
[[ "$image_ref" == "$expected_ref" ]] || fail "unexpected image ref: $image_ref"

escaped_hash=$(wgeasy_escape_compose_hash '$2a$10$abcdef')
[[ "$escaped_hash" == '$$2a$$10$$abcdef' ]] || fail "unexpected compose escape: $escaped_hash"

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT

cat > "$tmp_dir/docker" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" > "$DOCKER_ARGS_FILE"
dd bs=1 of="$DOCKER_STDIN_FILE" 2>/dev/null
printf '%s\n' '$2a$10$abcdefghijklmnopqrstuu9o8w7x6y5z4a3b2c1d0e9f8g7h6i5j'
STUB
chmod +x "$tmp_dir/docker"

secret='top secret with spaces and $dollar'
args_file="$tmp_dir/docker.args"
stdin_file="$tmp_dir/docker.stdin"
hash=$(
  PATH="$tmp_dir:/usr/bin:/bin" \
    DOCKER_ARGS_FILE="$args_file" \
    DOCKER_STDIN_FILE="$stdin_file" \
    wgeasy_generate_password_hash "$secret" "15"
)

[[ "$hash" == '$2a$10$abcdefghijklmnopqrstuu9o8w7x6y5z4a3b2c1d0e9f8g7h6i5j' ]] ||
  fail "unexpected generated hash: $hash"

if grep -Fq "$secret" "$args_file"; then
  fail "raw password leaked into docker arguments"
fi

grep -Fq -- "run --rm -i --entrypoint node ghcr.io/wg-easy/wg-easy:15 -e" "$args_file" ||
  fail "docker arguments did not include stdin-safe wg-easy hash command"

[[ "$(cat "$stdin_file")" == "$secret" ]] || fail "password was not sent over stdin"

echo "wgeasy helper tests passed"
