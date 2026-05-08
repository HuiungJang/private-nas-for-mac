#!/usr/bin/env bash
set -euo pipefail

GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"

# shellcheck source=scripts/lib/wgeasy.sh
source "$SCRIPT_DIR/scripts/lib/wgeasy.sh"

print_info() { echo -e "${BLUE}$1${NC}"; }
print_ok() { echo -e "${GREEN}$1${NC}"; }
print_err() { echo -e "${RED}$1${NC}"; }

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    print_err "Error: required command not found: $1"
    exit 1
  fi
}

reject_symlink_target() {
  local path="$1"

  if [[ -L "$path" ]]; then
    print_err "Refusing to use symlinked secret file: $path"
    return 1
  fi
}

ensure_private_env_file_permissions() {
  local path="$1"

  reject_symlink_target "$path" || return 1

  if [[ -f "$path" ]]; then
    chmod 600 "$path"
  fi
}

ensure_env_file() {
  ensure_private_env_file_permissions ".env" || return 1

  if [[ -f .env ]]; then
    print_ok ".env exists, skipping interactive setup."
    return
  fi

  print_info "Creating .env file..."

  local default_host
  default_host=$(curl -s ifconfig.me || echo "localhost")

  read -r -p "Enter your Public IP/Hostname for VPN [${default_host}]: " wg_host
  wg_host=${wg_host:-$default_host}

  read -r -p "Enter wg-easy image version [15]: " wg_easy_version
  wg_easy_version=${wg_easy_version:-15}

  wgeasy_validate_version "$wg_easy_version" || return 1

  read -r -p "Enter VPN Admin Password [admin123]: " wg_password
  wg_password=${wg_password:-admin123}

  print_info "Generating WireGuard admin password hash..."
  if ! wg_password_hash=$(wgeasy_generate_compose_password_hash "$wg_password" "$wg_easy_version"); then
    unset wg_password
    return 1
  fi
  unset wg_password

  local default_volumes
  if [[ "$OSTYPE" == darwin* ]]; then
    default_volumes="/Volumes"
  else
    default_volumes="/mnt"
  fi

  read -r -p "Enter Host Path to share [${default_volumes}]: " host_volumes_path
  host_volumes_path=${host_volumes_path:-$default_volumes}

  read -r -p "Enter DB user [nas_user]: " nas_user
  nas_user=${nas_user:-nas_user}

  read -r -p "Enter DB password [change_db_password]: " nas_password
  nas_password=${nas_password:-change_db_password}

  read -r -p "Enter DB name [nas_db]: " nas_db
  nas_db=${nas_db:-nas_db}



  read -r -p "Enter frontend bind address [127.0.0.1]: " frontend_bind_address
  frontend_bind_address=${frontend_bind_address:-127.0.0.1}

  read -r -p "Enter bootstrap admin password [change_me_now]: " bootstrap_admin_password
  bootstrap_admin_password=${bootstrap_admin_password:-change_me_now}

  local generated_jwt_secret
  generated_jwt_secret=$(openssl rand -base64 32)
  read -r -p "Enter JWT_SECRET (Base64, >=32 decoded bytes) [auto-generated]: " jwt_secret
  jwt_secret=${jwt_secret:-$generated_jwt_secret}

  local env_tmp
  env_tmp=$(mktemp ".env.tmp.XXXXXX")
  chmod 600 "$env_tmp"

  if ! cat > "$env_tmp" <<EOF
WG_HOST=${wg_host}
WG_EASY_VERSION=${wg_easy_version}
WG_PASSWORD_HASH=${wg_password_hash}
HOST_VOLUMES_PATH=${host_volumes_path}
NAS_USER=${nas_user}
NAS_PASSWORD=${nas_password}
NAS_DB=${nas_db}
APP_SECURITY_BOOTSTRAP_ADMIN_PASSWORD=${bootstrap_admin_password}
JWT_SECRET=${jwt_secret}
TRUSTED_PROXY_SUBNETS=127.0.0.1/32,::1/128
FRONTEND_BIND_ADDRESS=${frontend_bind_address}
EOF
  then
    rm -f "$env_tmp"
    return 1
  fi

  if [[ -L .env ]]; then
    rm -f "$env_tmp"
    print_err "Refusing to replace symlinked secret file: .env"
    return 1
  fi

  mv -f "$env_tmp" .env || {
    rm -f "$env_tmp"
    return 1
  }
  chmod 600 .env

  print_ok ".env created."
}

get_env_value() {
  local key="$1"
  awk -F'=' -v k="$key" '$1==k{print substr($0, index($0,"=")+1)}' .env | tail -n1
}

validate_jwt_secret() (
  local jwt_secret="$1"

  if [[ -z "$jwt_secret" ]]; then
    print_err "JWT_SECRET is missing in .env"
    exit 1
  fi

  local jwt_tmp_dir jwt_tmp_file
  jwt_tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/nas-jwt.XXXXXX")
  trap 'rm -rf "$jwt_tmp_dir"' EXIT
  chmod 700 "$jwt_tmp_dir"
  jwt_tmp_file="$jwt_tmp_dir/secret.bin"

  if ! (umask 077 && printf '%s' "$jwt_secret" | openssl base64 -d -A >"$jwt_tmp_file" 2>/dev/null); then
    print_err "JWT_SECRET must be valid Base64"
    exit 1
  fi
  chmod 600 "$jwt_tmp_file"

  local decoded_len
  decoded_len=$(wc -c <"$jwt_tmp_file" | tr -d ' ')

  if [[ "$decoded_len" -lt 32 ]]; then
    print_err "JWT_SECRET decode length must be at least 32 bytes (current: ${decoded_len})"
    exit 1
  fi

  exit 0
)

preflight_security_checks() {
  print_info "Running security preflight checks..."
  ensure_private_env_file_permissions ".env" || exit 1

  local wg_password_hash bootstrap_admin_password jwt_secret frontend_bind_address nas_user nas_password nas_db wg_easy_version
  wg_password_hash=$(get_env_value "WG_PASSWORD_HASH")
  bootstrap_admin_password=$(get_env_value "APP_SECURITY_BOOTSTRAP_ADMIN_PASSWORD")
  jwt_secret=$(get_env_value "JWT_SECRET")
  frontend_bind_address=$(get_env_value "FRONTEND_BIND_ADDRESS")
  nas_user=$(get_env_value "NAS_USER")
  nas_password=$(get_env_value "NAS_PASSWORD")
  nas_db=$(get_env_value "NAS_DB")
  wg_easy_version=$(get_env_value "WG_EASY_VERSION")

  if [[ -z "$wg_password_hash" ]]; then
    print_err "WG_PASSWORD_HASH is missing in .env"
    exit 1
  fi

  if [[ -z "$wg_easy_version" ]]; then
    print_err "WG_EASY_VERSION is missing in .env"
    exit 1
  fi

  if ! wgeasy_validate_version "$wg_easy_version"; then
    exit 1
  fi

  if [[ -z "$bootstrap_admin_password" ]]; then
    print_err "APP_SECURITY_BOOTSTRAP_ADMIN_PASSWORD is missing in .env"
    exit 1
  fi

  if [[ -z "$nas_user" || -z "$nas_password" || -z "$nas_db" ]]; then
    print_err "NAS_USER/NAS_PASSWORD/NAS_DB must be set in .env"
    exit 1
  fi

  if ! validate_jwt_secret "$jwt_secret"; then
    exit 1
  fi

  if [[ "${frontend_bind_address:-127.0.0.1}" == "0.0.0.0" ]]; then
    print_info "Warning: FRONTEND_BIND_ADDRESS=0.0.0.0 exposes port 80 on all interfaces. Ensure router/firewall blocks public ingress."
  fi

  if [[ -f "./config/db-data/PG_VERSION" ]]; then
    print_info "Notice: Existing PostgreSQL data detected (config/db-data)."
    print_info "If NAS_USER/NAS_PASSWORD/NAS_DB changed since first init, backend may fail to authenticate."
    print_info "If auth fails, backup data then reinitialize db-data or align credentials with existing DB credentials."
  fi

  print_ok "Security preflight checks passed."
}

main() {
  print_info "=== Private NAS Setup ==="

  require_cmd docker
  require_cmd docker-compose
  require_cmd openssl

  ensure_env_file
  preflight_security_checks

  print_info "Starting services..."

  if [[ "${REBUILD_VPN:-0}" == "1" ]]; then
    print_info "REBUILD_VPN=1 detected: rebuilding full stack (including VPN)"
    docker-compose up -d --build
  else
    if docker ps -a --format '{{.Names}}' | grep -qx "nas-vpn"; then
      print_info "Existing install detected: rebuilding app services only (VPN preserved)"
      docker-compose up -d nas-db wg-easy
      docker-compose up -d --build --no-deps nas-backend nas-frontend
      docker-compose up -d nas-vpn-proxy
    else
      print_info "First run detected: bringing up full stack"
      docker-compose up -d --build
    fi
  fi

  print_ok "=== Setup Complete ==="
  echo "Frontend: http://localhost"
  echo "VPN Admin: http://localhost:51821"
  echo "WireGuard Port: 51820/udp"
}

if [[ "${PRIVATE_NAS_SKIP_MAIN:-0}" != "1" ]]; then
  main "$@"
fi
