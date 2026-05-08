#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"

GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'
MIN_OPERATOR_PASSWORD_LENGTH=15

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

normalize_password_for_policy() {
  printf '%s' "$1" | awk '{$1=$1; print}' | tr '[:upper:]' '[:lower:]'
}

is_known_weak_password() {
  local normalized
  normalized=$(normalize_password_for_policy "$1")

  case "$normalized" in
    ""|admin|admin123|password|password123|changeme|change_me_now|changeit|default|letmein|private-nas|privatenas|nasadmin|replace_with_bcrypt_hash|replace_with_generated_bootstrap_password|replace_with_strong_password|replace_with_secure_password|replace_with_base64_secret)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

validate_operator_password() {
  local label="$1"
  local password="$2"

  if [[ -z "$password" ]]; then
    print_err "${label} cannot be empty."
    return 1
  fi

  if [[ "${#password}" -lt "$MIN_OPERATOR_PASSWORD_LENGTH" ]]; then
    print_err "${label} must be at least ${MIN_OPERATOR_PASSWORD_LENGTH} characters."
    return 1
  fi

  if is_known_weak_password "$password"; then
    print_err "${label} must not be a known weak default or placeholder."
    return 1
  fi

  return 0
}

generate_operator_password() {
  openssl rand -hex 18
}

resolve_operator_password_value() {
  local label="$1"
  local entered_value="$2"
  local generated_default="$3"
  local result_var="$4"
  local candidate

  candidate=${entered_value:-$generated_default}
  validate_operator_password "$label" "$candidate" || return 1
  printf -v "$result_var" '%s' "$candidate"
}

prompt_operator_password() {
  local label="$1"
  local generated_default="$2"
  local result_var="$3"
  local entered_value resolved_value

  if [[ ! -t 0 ]]; then
    print_err "${label} requires interactive input. Create .env with a strong value before running non-interactively."
    return 1
  fi

  while true; do
    read -r -p "Enter ${label} [generated: ${generated_default}]: " entered_value
    if resolve_operator_password_value "$label" "$entered_value" "$generated_default" resolved_value; then
      printf -v "$result_var" '%s' "$resolved_value"
      return 0
    fi
  done
}

ensure_env_file() {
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

  if ! wgeasy_validate_version "$wg_easy_version"; then
    return 1
  fi

  local generated_wg_password
  generated_wg_password=$(generate_operator_password)
  prompt_operator_password "VPN Admin Password" "$generated_wg_password" wg_password || return 1

  print_info "Generating WireGuard admin password hash..."
  if ! wg_password_hash=$(wgeasy_generate_compose_password_hash "$wg_password" "$wg_easy_version"); then
    unset wg_password
    print_err "Failed to generate WireGuard admin password hash."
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

  local generated_bootstrap_admin_password
  generated_bootstrap_admin_password=$(generate_operator_password)
  prompt_operator_password "bootstrap admin password" "$generated_bootstrap_admin_password" bootstrap_admin_password

  local generated_jwt_secret
  generated_jwt_secret=$(openssl rand -base64 32)
  read -r -p "Enter JWT_SECRET (Base64, >=32 decoded bytes) [auto-generated]: " jwt_secret
  jwt_secret=${jwt_secret:-$generated_jwt_secret}

  cat > .env <<EOF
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

  print_ok ".env created."
}

get_env_value() {
  local key="$1"
  awk -F'=' -v k="$key" '$1==k{print substr($0, index($0,"=")+1)}' .env | tail -n1
}

validate_jwt_secret() {
  local jwt_secret="$1"

  if [[ -z "$jwt_secret" ]]; then
    print_err "JWT_SECRET is missing in .env"
    return 1
  fi

  if ! printf '%s' "$jwt_secret" | openssl base64 -d -A >/tmp/nas_jwt_secret.bin 2>/dev/null; then
    print_err "JWT_SECRET must be valid Base64"
    return 1
  fi

  local decoded_len
  decoded_len=$(wc -c </tmp/nas_jwt_secret.bin | tr -d ' ')
  rm -f /tmp/nas_jwt_secret.bin

  if [[ "$decoded_len" -lt 32 ]]; then
    print_err "JWT_SECRET decode length must be at least 32 bytes (current: ${decoded_len})"
    return 1
  fi

  return 0
}

validate_bootstrap_admin_password_config() {
  validate_operator_password "APP_SECURITY_BOOTSTRAP_ADMIN_PASSWORD" "$1"
}

preflight_security_checks() {
  print_info "Running security preflight checks..."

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

  if ! validate_bootstrap_admin_password_config "$bootstrap_admin_password"; then
    print_err "Set APP_SECURITY_BOOTSTRAP_ADMIN_PASSWORD to a strong generated password or passphrase before starting."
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

if [[ "${PRIVATE_NAS_TEST_SOURCE_ONLY:-0}" != "1" ]]; then
  main "$@"
fi
