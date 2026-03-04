#!/usr/bin/env bash
# =============================================================================
# Start or restart Windflex services on the target server.
# Usage: sudo ./start-services.sh
#
# Behavior:
# - If Windflex containers are already running, prompt user to restart (apply .env changes).
# - If user confirms, bring containers down and start them with the env file.
# - If no containers are running, start services.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WINDFLEX_HOME="${WINDFLEX_HOME:-/opt/windflex}"
COMPOSE_FILE="${COMPOSE_FILE:-${WINDFLEX_HOME}/docker-compose.yml}"
ENV_FILE="${ENV_FILE:-${WINDFLEX_HOME}/.env}"

info(){ echo "[INFO] $*"; }
warn(){ echo "[WARN] $*"; }
die(){ echo "[ERR] $*" >&2; exit 1; }

# Determine compose command
if docker compose version &>/dev/null 2>&1; then
    COMPOSE_CMD="docker compose"
elif command -v docker-compose &>/dev/null; then
    COMPOSE_CMD="docker-compose"
else
    die "Docker Compose not found."
fi

# Validate files
[[ -f "${COMPOSE_FILE}" ]] || die "Compose file not found: ${COMPOSE_FILE}"
[[ -f "${ENV_FILE}" ]] || warn "Env file not found: ${ENV_FILE} (compose will run without --env-file)"

# Count running windflex containers
RUNNING=$(docker ps --format '{{.Names}}' 2>/dev/null | grep -c '^windflex-' || true)

if [[ ${RUNNING} -gt 0 ]]; then
    echo "Found ${RUNNING} running Windflex container(s)."
    read -rp "Restart services to apply .env changes? [y/N]: " ANSWER
    case "${ANSWER}" in
        [Yy]|[Yy][Ee][Ss])
            info "Stopping existing containers..."
            # bring containers down but preserve volumes
            ${COMPOSE_CMD} -f "${COMPOSE_FILE}" down || true

            info "Starting services with ${ENV_FILE}..."
            if [[ -f "${ENV_FILE}" ]]; then
                ${COMPOSE_CMD} -f "${COMPOSE_FILE}" --env-file "${ENV_FILE}" up -d
            else
                ${COMPOSE_CMD} -f "${COMPOSE_FILE}" up -d
            fi

            info "Services restarted."
            ;;
        *)
            info "Aborting: services left running."
            exit 0
            ;;
    esac
else
    info "No running Windflex containers detected. Starting services..."
    if [[ -f "${ENV_FILE}" ]]; then
        ${COMPOSE_CMD} -f "${COMPOSE_FILE}" --env-file "${ENV_FILE}" up -d
    else
        ${COMPOSE_CMD} -f "${COMPOSE_FILE}" up -d
    fi
    info "Services started."
fi

exit 0
