#!/usr/bin/env bash

WG_EASY_IMAGE_REPOSITORY="ghcr.io/wg-easy/wg-easy"

wgeasy_validate_version() {
  local version="${1:-}"
  local tag_pattern='[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}'
  local digest_pattern='sha256:[A-Fa-f0-9]{64}'

  if [[ "$version" =~ ^${tag_pattern}(@${digest_pattern})?$ ]]; then
    return 0
  fi

  echo "Invalid WG_EASY_VERSION: ${version}" >&2
  echo "Use a Docker tag such as '15' or '15@sha256:<64 hex chars>'." >&2
  return 1
}

wgeasy_image_ref() {
  local version="$1"

  wgeasy_validate_version "$version" || return 1
  printf '%s:%s\n' "$WG_EASY_IMAGE_REPOSITORY" "$version"
}

wgeasy_escape_compose_hash() {
  local password_hash="$1"

  printf '%s' "$password_hash" | sed 's/\$/\$\$/g'
}

wgeasy_hash_with_image() {
  local password="$1"
  local image_ref="$2"

  if ! command -v docker >/dev/null 2>&1; then
    echo "Error: docker is required to generate the wg-easy password hash." >&2
    return 1
  fi

  printf '%s' "$password" | docker run --rm -i --entrypoint node "$image_ref" -e '
const fs = require("fs");
const bcrypt = require("bcryptjs");
const password = fs.readFileSync(0, "utf8");
process.stdout.write(bcrypt.hashSync(password, 10));
'
}

wgeasy_generate_password_hash() {
  local password="$1"
  local version="$2"
  local image_ref

  image_ref=$(wgeasy_image_ref "$version") || return 1
  wgeasy_hash_with_image "$password" "$image_ref"
}

wgeasy_generate_compose_password_hash() {
  local password="$1"
  local version="$2"
  local raw_hash

  raw_hash=$(wgeasy_generate_password_hash "$password" "$version") || return 1
  wgeasy_escape_compose_hash "$raw_hash"
}
